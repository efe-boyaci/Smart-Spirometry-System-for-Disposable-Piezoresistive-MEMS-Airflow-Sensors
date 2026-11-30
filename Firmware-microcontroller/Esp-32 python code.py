#include <WiFi.h>
#include <Firebase_ESP_Client.h>
#include <addons/TokenHelper.h>
#include <addons/RTDBHelper.h>

// --- AĞ VE FIREBASE ---
#define WIFI_SSID "yourwıfı"      
#define WIFI_PASSWORD "password"       
#define DATABASE_URL "firebaselink" 
#define DATABASE_SECRET "password" 

FirebaseData fbdo;
FirebaseAuth auth;
FirebaseConfig config;

// --- DONANIM ---
#define SENSOR_PIN 34  
#define BOOT_BUTTON 0  

// --- PYTHON KODUNLA BİREBİR AYNI MATEMATİK DEĞİŞKENLERİ ---
const float DONANIM_SIFIR_NOKTASI = 1.28; // Sensör boşta dururken okuduğu ortalama voltaj
const float IIR_ALPHA = 0.05;             // Pürüzsüzlük derecesi
const float DEADZONE_THRESHOLD = 0.015;   // Titremeyi yutacak eşik
const float m = -10.0;                    // Akış çarpanı

// Filtre hafızaları
const int MEDIAN_WINDOW = 7;
float raw_v_queue[MEDIAN_WINDOW];
int queue_idx = 0, queue_count = 0;

float filtreli_delta_v = 0.0;
bool ilk_veri_alindi = false;

float prev_t = 0.0;
float prev_flow = 0.0;
float cum_volume = 0.0;

unsigned long baslangic_zamani = 0;
unsigned long son_okuma_zamani = 0;

const int MAX_NOKTA = 500;
float t_list[MAX_NOKTA], f_list[MAX_NOKTA], v_list[MAX_NOKTA];
int data_count = 0;

void setup() {
  Serial.begin(115200);
  pinMode(BOOT_BUTTON, INPUT_PULLUP);
  
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  while (WiFi.status() != WL_CONNECTED) { delay(500); }
  
  config.database_url = DATABASE_URL;
  config.signer.tokens.legacy_token = DATABASE_SECRET;
  Firebase.begin(&config, &auth);
  fbdo.setBSSLBufferSize(16384, 16384); 
  
  baslangic_zamani = millis();
}

void loop() {
  unsigned long simdiki_zaman = millis();
  
  if (simdiki_zaman - son_okuma_zamani >= 20) {
    son_okuma_zamani = simdiki_zaman;

    // 1. OVERSAMPLING (Donanımsal Wi-Fi gürültüsünü ezmek için)
    long toplam_analog = 0;
    for(int i = 0; i < 64; i++) { 
      toplam_analog += analogRead(SENSOR_PIN); 
    }
    float ham_Vout = ((float)toplam_analog / 64.0 / 4095.0) * 3.3; 

    // 2. MEDYAN FİLTRESİ
    raw_v_queue[queue_idx] = ham_Vout;
    queue_idx = (queue_idx + 1) % MEDIAN_WINDOW;
    if (queue_count < MEDIAN_WINDOW) queue_count++;

    if (queue_count >= MEDIAN_WINDOW) {
      float sorted[MEDIAN_WINDOW];
      for(int i=0; i<MEDIAN_WINDOW; i++) sorted[i] = raw_v_queue[i];
      for(int i=0; i<MEDIAN_WINDOW-1; i++) {
        for(int j=0; j<MEDIAN_WINDOW-i-1; j++) {
          if(sorted[j] > sorted[j+1]) { float temp = sorted[j]; sorted[j] = sorted[j+1]; sorted[j+1] = temp; }
        }
      }
      float temiz_Vout = sorted[MEDIAN_WINDOW / 2];
      float t = (simdiki_zaman - baslangic_zamani) / 1000.0;

      // 1. Ham Delta V Hesabı
      float ham_delta_v = temiz_Vout - DONANIM_SIFIR_NOKTASI;
      
      // 2. IIR Dijital Filtre (Önce Pürüzsüzleştir)
      if (!ilk_veri_alindi) { 
        filtreli_delta_v = ham_delta_v; 
        ilk_veri_alindi = true; 
      } else { 
        filtreli_delta_v = (IIR_ALPHA * ham_delta_v) + ((1.0 - IIR_ALPHA) * filtreli_delta_v); 
      }

      // 3. Ölü Bölge (Deadzone) Koruması (En son titremeleri yut)
      float nihai_v = 0.0;
      if (abs(filtreli_delta_v) < DEADZONE_THRESHOLD) {
        nihai_v = 0.0;
      } else {
        nihai_v = filtreli_delta_v;
      }

      // 4. Akış Hesabı
      float flow = m * nihai_v;

      // Hacim İntegrali
      float dt = t - prev_t;
      if (dt > 0.0 && dt <= 0.5) cum_volume += 0.5 * (flow + prev_flow) * dt;
      prev_t = t; prev_flow = flow;

      // Python'a 3 veriyi yolla (Voltaj, Akış, Hacim)
      Serial.print(temiz_Vout); Serial.print(","); Serial.print(flow); Serial.print(","); Serial.println(cum_volume); 

      // Hafızaya Kaydet
      if (data_count < MAX_NOKTA) {
        t_list[data_count] = t; f_list[data_count] = flow; v_list[data_count] = cum_volume;
        data_count++;
      }
    }
  }

  // BOOT Tuşu ile Firebase'e Gönderme (TAM FIFO MANTIĞI)
  if (digitalRead(BOOT_BUTTON) == LOW) {
    delay(200); 
    if (data_count > 0) {
      Serial.println("Firebase FIFO Kayit Basliyor, lutfen bekleyin...");
      
      // 1. Bilgisayardaki verileri tek bir dev string'de birleştir
      String payload = ""; payload.reserve(10000);
      for (int i = 0; i < data_count; i++) {
        char buffer[32]; snprintf(buffer, sizeof(buffer), "%.2f,%.2f,%.2f", t_list[i], v_list[i], f_list[i]);
        if (i > 0) payload += "|"; payload += buffer;
      }

      // 2. Firebase'den eski verileri okuma hazırlığı
      FirebaseData fbdo_okuma; 
      fbdo_okuma.setBSSLBufferSize(16384, 2048); 
      String eski_deneme_2 = ""; 
      String eski_deneme_3 = "";

      // 3. Deneme_2 ve Deneme_3'ü Firebase'den çek
      if (Firebase.RTDB.getString(&fbdo_okuma, "/Spirometre/Arsiv/Deneme_2")) {
        eski_deneme_2 = fbdo_okuma.stringData();
      }
      if (Firebase.RTDB.getString(&fbdo_okuma, "/Spirometre/Arsiv/Deneme_3")) {
        eski_deneme_3 = fbdo_okuma.stringData();
      }

      // 4. Verileri bir alt basamağa kaydır (Kaydırma İşlemi)
      if (eski_deneme_2 != "") {
        Firebase.RTDB.setString(&fbdo, "/Spirometre/Arsiv/Deneme_1", eski_deneme_2);
      }
      if (eski_deneme_3 != "") {
        Firebase.RTDB.setString(&fbdo, "/Spirometre/Arsiv/Deneme_2", eski_deneme_3);
      }

      // 5. En taze veriyi Deneme_3 olarak en üste kaydet
      Firebase.RTDB.setString(&fbdo, "/Spirometre/Arsiv/Deneme_3", payload);

      Serial.println("FIFO Kayit Basarili! Hafiza Sifirlandi.");

      // 6. Sonraki test için ESP32'nin içini temizle
      cum_volume = 0.0; data_count = 0; baslangic_zamani = millis(); prev_t = 0.0;
    }
  }
}