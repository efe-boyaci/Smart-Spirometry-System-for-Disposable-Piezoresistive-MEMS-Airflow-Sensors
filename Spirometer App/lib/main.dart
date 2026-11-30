import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

void main() {
  runApp(const SpirometreApp());
}

class SpirometreApp extends StatelessWidget {
  const SpirometreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Spirometre Pro',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const FinalGrafikEkrani(),
    );
  }
}

class FinalGrafikEkrani extends StatefulWidget {
  const FinalGrafikEkrani({super.key});

  @override
  State<FinalGrafikEkrani> createState() => _FinalGrafikEkraniState();
}

class _FinalGrafikEkraniState extends State<FinalGrafikEkrani> {
  // DENEME SİSTEMİ VERİLERİ (Trial 1, 2, 3)
  List<List<Offset>> fvTrials = [[], [], []];
  List<List<Offset>> vtTrials = [[], [], []];
  
  int activeTrial = 0; // Hangi deneme aktif (0, 1, 2)
  bool showOverlay = false; // Tüm denemeleri üst üste gösterme modu
  
  final List<Color> trialColors = [Colors.blue, Colors.green, Colors.red];

  Timer? _timer;
  
  // DİNAMİK EKSEN SINIRLARI
  double _minX_FV = 0, _maxX_FV = 1;
  double _minY_FV = -1, _maxY_FV = 1;

  double _minX_VT = 0, _maxX_VT = 1;
  double _minY_VT = 0, _maxY_VT = 1;
  
  int _aktifEkran = 0; // 0: F/V, 1: V/T, 2: Tablo
  final List<String> _ekranBasliklari = [
    "Akış - Hacim (F/V) Döngüsü",
    "Hacim - Zaman (V/T) Grafiği",
    "Detaylı Test Sonuç Tablosu"
  ];

  // DOKUNMATİK ETKİLEŞİM İÇİN DEĞİŞKENLER
  Offset? _touchFV;
  Offset? _touchVT;

  // HASTA BİLGİLERİ 
  String patientName = "Kayıtsız Hasta";
  int age = 25;
  int heightCm = 175;
  int weightKg = 70;
  bool isMale = true; 

  // TIBBİ DEĞERLER (Şu anki aktif denemeye göre güncellenir)
  double fvcValue = 0.0;
  double fev1Value = 0.0;
  double pefValue = 0.0;

  // YENİ FIREBASE BAĞLANTISI (Spirometre klasörünün tamamını okur)
  final String firebaseLink =
      'https://spirometerproject-e7784-default-rtdb.europe-west1.firebasedatabase.app/Spirometre.json?auth=JSevyw2n6WTpJ8edL4JRRXrqOdmtx6DgfBhd12us';

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1000), (timer) {
      _firebaseVeriCek();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // TIBBİ HESAPLAMALAR
  double get bmi => (weightKg > 0 && heightCm > 0) ? weightKg / pow(heightCm / 100, 2) : 0;
  
  double get fvcPred {
    double h = heightCm / 100;
    return isMale ? ((5.76 * h) - (0.026 * age) - 4.34) : ((4.43 * h) - (0.026 * age) - 2.89);
  }
  
  double get fev1Pred {
    double h = heightCm / 100;
    return isMale ? ((4.30 * h) - (0.029 * age) - 2.49) : ((3.95 * h) - (0.025 * age) - 2.60);
  }
  
  double get pefPred {
    double h = heightCm / 100;
    return isMale ? (6.14 * h) : (5.50 * h);
  }

  double get fvcPercent => (fvcPred > 0 && fvcValue > 0) ? (fvcValue / fvcPred) * 100 : 0;
  double get fev1Percent => (fev1Pred > 0 && fev1Value > 0) ? (fev1Value / fev1Pred) * 100 : 0;
  double get pefPercent => (pefPred > 0 && pefValue > 0) ? (pefValue / pefPred) * 100 : 0;
  double get ratio => (fvcValue > 0) ? (fev1Value / fvcValue) * 100 : 0.0;

  Color get healthColor {
    if (fvcValue <= 0.1) return Colors.grey;
    if (ratio >= 80) return Colors.green;
    if (ratio >= 65) return Colors.orange;
    return Colors.red;
  }

  String get healthDescription {
    if (fvcValue <= 0.1) return "Test bekleniyor. Lütfen cihaza güçlüce üfleyin.";
    if (ratio >= 80) return "Normal solunum fonksiyonu. Havayollarınız açık ve sağlıklı.";
    if (ratio >= 65) return "Hafif/Orta havayolu daralması. Erken evre tıkanıklık şüphesi.";
    return "Ciddi havayolu tıkanıklığı! Astım veya KOAH belirtisi olabilir.";
  }

  // YENİ FIREBASE PARSER MANTIĞI (Arşiv içindeki 3 denemeyi aynı anda okur)
  Future<void> _firebaseVeriCek() async {
    try {
      final cevap = await http.get(Uri.parse(firebaseLink));

      if (cevap.statusCode == 200 && cevap.body != 'null') {
        Map<String, dynamic> gelenVeri = jsonDecode(cevap.body);

        if (gelenVeri.containsKey('Arsiv')) {
          Map<String, dynamic> arsiv = gelenVeri['Arsiv'];

          // 3 Denemeyi Firebase'den sırayla al
          List<String> rawTrials = [
            arsiv['Deneme_1']?.toString() ?? "",
            arsiv['Deneme_2']?.toString() ?? "",
            arsiv['Deneme_3']?.toString() ?? ""
          ];

          List<List<Offset>> yeniFV = [[], [], []];
          List<List<Offset>> yeniVT = [[], [], []];

          for (int i = 0; i < 3; i++) {
            if (rawTrials[i].isNotEmpty) {
              List<String> parcalar = rawTrials[i].split('|');
              for (String parca in parcalar) {
                if (parca.contains(',')) {
                  List<String> xy = parca.split(',');
                  if (xy.length == 3) {
                    double zaman = double.tryParse(xy[0]) ?? 0.0;
                    double hacim = double.tryParse(xy[1]) ?? 0.0;
                    double akis = double.tryParse(xy[2]) ?? 0.0;
                    
                    if (!zaman.isNaN && !hacim.isNaN && !akis.isNaN) {
                      yeniFV[i].add(Offset(hacim, akis));
                      yeniVT[i].add(Offset(zaman, hacim));
                    }
                  }
                }
              }
            }
          }

          if (mounted) {
            setState(() {
              fvTrials = yeniFV;
              vtTrials = yeniVT;

              // GRAFİKLERİN EKSENLERİNİ AYARLAMA (3 Grafiğin de sığacağı en büyük alanı bul)
              double xMinFV = 0, xMaxFV = 0.01, yMinFV = 0, yMaxFV = 0.01;
              double xMinVT = 0, xMaxVT = 0.01, yMinVT = 0, yMaxVT = 0.01;
              
              for (var trial in fvTrials) {
                if (trial.isNotEmpty) {
                  xMinFV = min(xMinFV, trial.map((e) => e.dx).reduce(min));
                  xMaxFV = max(xMaxFV, trial.map((e) => e.dx).reduce(max));
                  yMinFV = min(yMinFV, trial.map((e) => e.dy).reduce(min));
                  yMaxFV = max(yMaxFV, trial.map((e) => e.dy).reduce(max));
                }
              }
              
              for (var trial in vtTrials) {
                if (trial.isNotEmpty) {
                  xMinVT = min(xMinVT, trial.map((e) => e.dx).reduce(min));
                  xMaxVT = max(xMaxVT, trial.map((e) => e.dx).reduce(max));
                  yMinVT = min(yMinVT, trial.map((e) => e.dy).reduce(min));
                  yMaxVT = max(yMaxVT, trial.map((e) => e.dy).reduce(max));
                }
              }

              double xRangeFV = xMaxFV - xMinFV; if (xRangeFV < 0.01) xRangeFV = 0.01; 
              _minX_FV = xMinFV - (xRangeFV * 0.1); _maxX_FV = xMaxFV + (xRangeFV * 0.1);

              double yRangeFV = yMaxFV - yMinFV; if (yRangeFV < 0.01) yRangeFV = 0.01; 
              _minY_FV = yMinFV - (yRangeFV * 0.1); _maxY_FV = yMaxFV + (yRangeFV * 0.1);

              double xRangeVT = xMaxVT - xMinVT; if (xRangeVT < 0.01) xRangeVT = 0.01; 
              _minX_VT = xMinVT - (xRangeVT * 0.05); _maxX_VT = xMaxVT + (xRangeVT * 0.05);

              double yRangeVT = yMaxVT - yMinVT; if (yRangeVT < 0.01) yRangeVT = 0.01; 
              _minY_VT = yMinVT - (yRangeVT * 0.1); _maxY_VT = yMaxVT + (yRangeVT * 0.1);

              // TIBBİ DEĞERLERİ GÜNCELLE (Şu an ekranda hangi denemeye bakılıyorsa ona göre)
              List<Offset> currentVT = vtTrials[activeTrial];
              List<Offset> currentFV = fvTrials[activeTrial];
              
              if (currentFV.isNotEmpty && currentVT.isNotEmpty) {
                fvcValue = currentFV.map((e) => e.dx).reduce(max);
                pefValue = currentFV.map((e) => e.dy).reduce(max);
                
                fev1Value = 0.0;
                double baslangicZamani = currentVT.first.dx; 
                for (var nokta in currentVT) {
                  if (nokta.dx - baslangicZamani >= 1.0) { 
                    fev1Value = nokta.dy; 
                    break;
                  }
                }
                if (fev1Value == 0.0) fev1Value = currentVT.last.dy; 
              } else {
                fvcValue = 0.0; pefValue = 0.0; fev1Value = 0.0;
              }
            });
          }
        }
      }
    } catch (e) {
      debugPrint("Veri Çekme Hatası: $e");
    }
  }

  void _ekranDegistir(int yon) {
    setState(() {
      _aktifEkran += yon;
      if (_aktifEkran > 2) _aktifEkran = 0;
      if (_aktifEkran < 0) _aktifEkran = 2;
    });
  }

  // ====================================================================
  // ARKA PLANDA PDF İÇİN GRAFİK FOTOĞRAFI ÇEKME MOTORU
  // ====================================================================
  Future<Uint8List> _createGraphImage(List<List<Offset>> lines, List<Color> colors, bool isFV) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = const Size(500, 350);
    
    // Beyaz arkaplan
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = Colors.white);
    
    final painter = MatplotlibRessami(
      cizgiler: lines,
      renkler: colors,
      minX: isFV ? _minX_FV : _minX_VT,
      maxX: isFV ? _maxX_FV : _maxX_VT,
      minY: isFV ? _minY_FV : _minY_VT,
      maxY: isFV ? _maxY_FV : _maxY_VT,
      xLabel: isFV ? "Volume (L)" : "Time (s)",
      yLabel: isFV ? "Flow (L/s)" : "Volume (L)",
      touchOffset: null, 
    );
    
    painter.paint(canvas, size);
    final picture = recorder.endRecording();
    final img = await picture.toImage(size.width.toInt(), size.height.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }

  // ====================================================================
  // PDF OLUŞTURMA VE PAYLAŞMA
  // ====================================================================
  Future<void> _generateAndSharePDF() async {
    bool hasAnyData = fvTrials.any((trial) => trial.isNotEmpty);
    if (!hasAnyData) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("PDF oluşturmak için en az bir deneme yapmalısınız!")));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Klinik Rapor Hazırlanıyor...")));
    
    final pdf = pw.Document();
    
    final imgFV1 = fvTrials[0].isNotEmpty ? await _createGraphImage([fvTrials[0]], [Colors.blue], true) : null;
    final imgFV2 = fvTrials[1].isNotEmpty ? await _createGraphImage([fvTrials[1]], [Colors.green], true) : null;
    final imgFV3 = fvTrials[2].isNotEmpty ? await _createGraphImage([fvTrials[2]], [Colors.red], true) : null;
    final imgOverlayFV = await _createGraphImage(fvTrials, trialColors, true);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Text("Klinik Spirometre Test Raporu", style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColors.teal)),
            ),
            pw.SizedBox(height: 10),
            
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text("Hasta Adı: $patientName", style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 5),
                  pw.Text("Yaş: $age  |  Boy: $heightCm cm  |  Kilo: $weightKg kg  |  Cinsiyet: ${isMale ? 'Erkek' : 'Kadın'}"),
                  pw.Text("Vücut Kitle İndeksi (BMI): ${bmi.toStringAsFixed(1)}"),
                  pw.SizedBox(height: 5),
                  pw.Text("Durum Analizi: $healthDescription", style: pw.TextStyle(color: ratio >= 80 ? PdfColors.green : PdfColors.red)),
                ]
              )
            ),
            pw.SizedBox(height: 20),

            pw.Text("Test Parametreleri (Aktif Deneme ${activeTrial + 1})", style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Table.fromTextArray(
              headers: ['Parametre', 'Ölçülen', 'Beklenen', '% Değer'],
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
              data: [
                ['FVC (L)', fvcValue.toStringAsFixed(2), fvcPred.toStringAsFixed(2), '%${fvcPercent.toStringAsFixed(0)}'],
                ['FEV1 (L)', fev1Value.toStringAsFixed(2), fev1Pred.toStringAsFixed(2), '%${fev1Percent.toStringAsFixed(0)}'],
                ['PEF (L/s)', pefValue.toStringAsFixed(2), pefPred.toStringAsFixed(2), '%${pefPercent.toStringAsFixed(0)}'],
                ['FEV1/FVC %', ratio.toStringAsFixed(1), '> 80.0', ratio >= 80 ? 'Normal' : 'Düşük'],
              ],
            ),
            pw.SizedBox(height: 20),

            pw.Text("1. Tüm Denemeler Karşılaştırması (F/V Döngüsü)", style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.Text("Mavi: Deneme 1 | Yeşil: Deneme 2 | Kırmızı: Deneme 3", style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            pw.SizedBox(height: 5),
            pw.Image(pw.MemoryImage(imgOverlayFV), height: 200),
            pw.SizedBox(height: 20),

            pw.Text("2. Bireysel Test Eğrileri (F/V)", style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (imgFV1 != null) pw.Column(children: [pw.Text("Deneme 1"), pw.Image(pw.MemoryImage(imgFV1), width: 220)]),
                if (imgFV2 != null) pw.Column(children: [pw.Text("Deneme 2"), pw.Image(pw.MemoryImage(imgFV2), width: 220)]),
                if (imgFV3 != null) pw.Column(children: [pw.Text("Deneme 3"), pw.Image(pw.MemoryImage(imgFV3), width: 220)]),
              ]
            ),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: '${patientName.replaceAll(" ", "_")}_Spirometre_Raporu.pdf',
    );
  }

  // ====================================================================
  // UI KISMI
  // ====================================================================
  @override
  Widget build(BuildContext context) {
    double screenHeight = MediaQuery.of(context).size.height;
    double dynamicGraphHeight = max(280.0, screenHeight * 0.40);

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text('Akıllı Spirometre', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: "PDF Çıktısı Al",
            onPressed: _generateAndSharePDF,
          ),
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: "Raporu Paylaş",
            onPressed: _generateAndSharePDF,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. HASTA BİLGİ KARTI
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.teal.shade200),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              decoration: const InputDecoration(labelText: "Hasta İsim - Soyisim", isDense: true),
                              onChanged: (val) => patientName = val,
                            ),
                          ),
                          const SizedBox(width: 15),
                          Column(
                            children: [
                              const Text("FEV1/FVC", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    height: 50, width: 50,
                                    child: CircularProgressIndicator(
                                      value: fvcValue > 0 ? ratio / 100 : 0,
                                      strokeWidth: 6,
                                      backgroundColor: Colors.grey[300],
                                      color: healthColor,
                                    ),
                                  ),
                                  Text("${ratio.toStringAsFixed(0)}%", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: healthColor)),
                                ],
                              ),
                            ],
                          )
                        ],
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(child: _miniInput("Yaş", age.toString(), (val) => setState(() => age = int.tryParse(val) ?? 25))),
                          const SizedBox(width: 10),
                          Expanded(child: _miniInput("Boy (cm)", heightCm.toString(), (val) => setState(() => heightCm = int.tryParse(val) ?? 175))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: _miniInput("Kilo (kg)", weightKg.toString(), (val) => setState(() => weightKg = int.tryParse(val) ?? 70))),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<bool>(
                              value: isMale,
                              decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12), border: OutlineInputBorder()),
                              items: const [DropdownMenuItem(value: true, child: Text("Erkek")), DropdownMenuItem(value: false, child: Text("Kadın"))],
                              onChanged: (val) => setState(() => isMale = val ?? true),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 15),

                // 2. DENEME SEÇİM BUTONLARI
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildTrialBtn("Deneme 1", 0, Colors.blue),
                      _buildTrialBtn("Deneme 2", 1, Colors.green),
                      _buildTrialBtn("Deneme 3", 2, Colors.red),
                      _buildTrialBtn("Kıyasla (Overlay)", 3, Colors.purple),
                    ],
                  ),
                ),
                const SizedBox(height: 15),

                // 3. TEŞHİS VE TRAFİK LAMBALARI 
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
                  child: Row(
                    children: [
                      Column(
                        children: [
                          _trafficLight(Colors.red, fvcValue > 0.1 && ratio < 65),
                          const SizedBox(height: 6),
                          _trafficLight(Colors.orange, fvcValue > 0.1 && ratio >= 65 && ratio < 80),
                          const SizedBox(height: 6),
                          _trafficLight(Colors.green, fvcValue > 0.1 && ratio >= 80),
                        ],
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Durum Analizi (Deneme ${activeTrial + 1}):", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 4),
                            Text(showOverlay ? "Karşılaştırma Modu Aktif" : healthDescription, style: TextStyle(fontSize: 13, color: Colors.grey.shade800, fontStyle: FontStyle.italic)),
                          ],
                        ),
                      )
                    ],
                  ),
                ),
                const SizedBox(height: 15),

                // 4. ÇOKLU EKRAN ALANI (Grafikler)
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        decoration: BoxDecoration(color: Colors.teal.shade50, borderRadius: const BorderRadius.vertical(top: Radius.circular(16))),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(icon: const Icon(Icons.arrow_back_ios, size: 18), onPressed: () => _ekranDegistir(-1), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
                            Expanded(
                              child: Text(_ekranBasliklari[_aktifEkran], textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal)),
                            ),
                            IconButton(icon: const Icon(Icons.arrow_forward_ios, size: 18), onPressed: () => _ekranDegistir(1), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
                          ],
                        ),
                      ),
                      
                      Container(
                        height: dynamicGraphHeight, 
                        width: double.infinity, 
                        padding: const EdgeInsets.all(12),
                        child: _aktifEkran == 0 ? _buildFVGraph()
                             : _aktifEkran == 1 ? _buildVTGraph()
                             : _buildTable(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // YARDIMCI WIDGET'LAR
  Widget _buildTrialBtn(String text, int index, Color color) {
    bool isSelected = (index == 3) ? showOverlay : (activeTrial == index && !showOverlay);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: isSelected ? color : Colors.white,
          foregroundColor: isSelected ? Colors.white : color,
          side: BorderSide(color: color),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onPressed: () {
          setState(() {
            if (index == 3) {
              showOverlay = true;
            } else {
              showOverlay = false;
              activeTrial = index;
            }
          });
        },
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    );
  }

  Widget _miniInput(String label, String initVal, Function(String) onChanged) {
    return TextFormField(
      initialValue: initVal,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12), border: const OutlineInputBorder()),
      onChanged: onChanged,
    );
  }

  Widget _trafficLight(Color color, bool isActive) {
    return Container(
      width: 18, height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isActive ? color : color.withOpacity(0.1), 
        boxShadow: isActive ? [BoxShadow(color: color.withOpacity(0.6), blurRadius: 8, spreadRadius: 1)] : [],
        border: Border.all(color: isActive ? Colors.black26 : Colors.transparent, width: 1),
      ),
    );
  }

  // GRAFİK ÇİZİCİLER
  Widget _buildFVGraph() {
    List<List<Offset>> linesToDraw = showOverlay ? fvTrials : [fvTrials[activeTrial]];
    List<Color> colorsToDraw = showOverlay ? trialColors : [trialColors[activeTrial]];

    return GestureDetector(
      onPanUpdate: (details) => setState(() => _touchFV = details.localPosition),
      onPanDown: (details) => setState(() => _touchFV = details.localPosition),
      onPanEnd: (details) => setState(() => _touchFV = null),
      child: Container(
        color: Colors.transparent, 
        child: SizedBox.expand(
          child: CustomPaint(
            painter: MatplotlibRessami(
              cizgiler: linesToDraw,
              renkler: colorsToDraw,
              minX: _minX_FV, maxX: _maxX_FV, minY: _minY_FV, maxY: _maxY_FV,
              xLabel: "Volume (L)", yLabel: "Flow (L/s)",
              touchOffset: _touchFV, 
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVTGraph() {
    List<List<Offset>> linesToDraw = showOverlay ? vtTrials : [vtTrials[activeTrial]];
    List<Color> colorsToDraw = showOverlay ? trialColors : [trialColors[activeTrial]];

    return GestureDetector(
      onPanUpdate: (details) => setState(() => _touchVT = details.localPosition),
      onPanDown: (details) => setState(() => _touchVT = details.localPosition),
      onPanEnd: (details) => setState(() => _touchVT = null),
      child: Container(
        color: Colors.transparent,
        child: SizedBox.expand(
          child: CustomPaint(
            painter: MatplotlibRessami(
              cizgiler: linesToDraw,
              renkler: colorsToDraw,
              minX: _minX_VT, maxX: _maxX_VT, minY: _minY_VT, maxY: _maxY_VT, 
              xLabel: "Time (s)", yLabel: "Volume (L)",
              touchOffset: _touchVT, 
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 25,
        headingRowColor: MaterialStateProperty.all(Colors.teal.shade50), 
        columns: const [
          DataColumn(label: Text('Parametre', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('Ölçülen', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('Beklenen', style: TextStyle(fontWeight: FontWeight.bold))),
          DataColumn(label: Text('% Değer', style: TextStyle(fontWeight: FontWeight.bold))),
        ],
        rows: [
          _createRow("FVC (L)", fvcValue, fvcPred, fvcPercent),
          _createRow("FEV 1 (L)", fev1Value, fev1Pred, fev1Percent),
          _createRow("PEF (L/s)", pefValue, pefPred, pefPercent),
          DataRow(cells: [
            const DataCell(Text("FEV1/FVC %", style: TextStyle(fontWeight: FontWeight.bold))),
            DataCell(Text(ratio.toStringAsFixed(1))),
            const DataCell(Text("> 80.0")), 
            DataCell(Text(ratio >= 80 ? "Normal" : "Düşük", style: TextStyle(color: ratio >= 80 ? Colors.green : Colors.red, fontWeight: FontWeight.bold))),
          ]),
        ],
      ),
    );
  }

  DataRow _createRow(String name, double pre, double pred, double pct) {
    return DataRow(cells: [
      DataCell(Text(name, style: const TextStyle(fontWeight: FontWeight.bold))),
      DataCell(Text(pre.toStringAsFixed(2))),
      DataCell(Text(pred.toStringAsFixed(2))),
      DataCell(Text("%${pct.toStringAsFixed(0)}", style: TextStyle(color: pct >= 80 ? Colors.green : Colors.red, fontWeight: FontWeight.bold))),
    ]);
  }
}

// =========================================================================
// PYTHON MATPLOTLIB ÇİZİM MOTORU
// =========================================================================
class MatplotlibRessami extends CustomPainter {
  final List<List<Offset>> cizgiler;
  final List<Color> renkler;
  final double minX, maxX, minY, maxY;
  final String xLabel, yLabel;
  final Offset? touchOffset; 

  MatplotlibRessami({
    required this.cizgiler, required this.renkler,
    required this.minX, required this.maxX, required this.minY, required this.maxY,
    required this.xLabel, required this.yLabel,
    this.touchOffset,
  });

  String formatTick(double val) {
    if (val == 0) return "0.0";
    double absVal = val.abs();
    if (absVal < 0.01) return val.toStringAsFixed(3); 
    if (absVal < 1.0) return val.toStringAsFixed(2);  
    return val.toStringAsFixed(1);                    
  }

  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()..color = Colors.black87..strokeWidth = 1.0..style = PaintingStyle.stroke;
    final gridPaint = Paint()..color = Colors.grey.shade300..strokeWidth = 1.0; 
    final zeroPaint = Paint()..color = Colors.grey.shade600..strokeWidth = 1.0..style = PaintingStyle.stroke; 

    double leftPadding = 35; 
    double bottomPadding = 35; 
    
    double drawWidth = size.width - leftPadding;
    double drawHeight = size.height - bottomPadding;

    double rangeX = maxX - minX;
    if (rangeX <= 0) rangeX = 0.01;
    double scaleX = drawWidth / rangeX;

    double rangeY = maxY - minY;
    if (rangeY <= 0) rangeY = 0.01;
    double scaleY = drawHeight / rangeY;

    Offset toPixel(Offset point) {
      double px = leftPadding + ((point.dx - minX) * scaleX);
      double py = drawHeight - ((point.dy - minY) * scaleY);
      return Offset(px, py);
    }

    // DIŞ ÇERÇEVE
    canvas.drawRect(Rect.fromLTRB(leftPadding, 0, size.width, drawHeight), borderPaint);

    // IZGARALAR
    int gridCount = 5;
    for (int i = 0; i <= gridCount; i++) {
      double yVal = minY + (maxY - minY) * (i / gridCount);
      double yPos = drawHeight - ((yVal - minY) * scaleY);
      
      if (i > 0 && i < gridCount) {
        canvas.drawLine(Offset(leftPadding, yPos), Offset(size.width, yPos), gridPaint);
      }
      
      TextPainter tpY = TextPainter(text: TextSpan(text: formatTick(yVal), style: const TextStyle(color: Colors.black87, fontSize: 9)), textDirection: TextDirection.ltr);
      tpY.layout();
      tpY.paint(canvas, Offset(leftPadding - tpY.width - 4, yPos - tpY.height / 2));

      double xVal = minX + (maxX - minX) * (i / gridCount);
      double xPos = leftPadding + ((xVal - minX) * scaleX);
      
      if (i > 0 && i < gridCount) {
        canvas.drawLine(Offset(xPos, 0), Offset(xPos, drawHeight), gridPaint);
      }

      TextPainter tpX = TextPainter(text: TextSpan(text: formatTick(xVal), style: const TextStyle(color: Colors.black87, fontSize: 9)), textDirection: TextDirection.ltr);
      tpX.layout();
      tpX.paint(canvas, Offset(xPos - tpX.width / 2, drawHeight + 6));
    }

    // SIFIR EKSENLERİ
    double zeroY = drawHeight - ((0 - minY) * scaleY);
    double zeroX = leftPadding + ((0 - minX) * scaleX);
    
    if (zeroY > 0 && zeroY < drawHeight) {
      canvas.drawLine(Offset(leftPadding, zeroY), Offset(size.width, zeroY), zeroPaint);
    }
    if (zeroX > leftPadding && zeroX < size.width) {
      canvas.drawLine(Offset(zeroX, 0), Offset(zeroX, drawHeight), zeroPaint);
    }

    // EKSEN İSİMLERİ 
    TextPainter yLabelPainter = TextPainter(text: TextSpan(text: yLabel, style: const TextStyle(color: Colors.black, fontSize: 10)), textDirection: TextDirection.ltr);
    yLabelPainter.layout();
    
    canvas.save();
    canvas.translate(10, drawHeight / 2 + yLabelPainter.width / 2);
    canvas.rotate(-pi / 2);
    yLabelPainter.paint(canvas, const Offset(0, 0));
    canvas.restore();

    TextPainter xLabelPainter = TextPainter(text: TextSpan(text: xLabel, style: const TextStyle(color: Colors.black, fontSize: 10)), textDirection: TextDirection.ltr);
    xLabelPainter.layout();
    xLabelPainter.paint(canvas, Offset(leftPadding + drawWidth / 2 - xLabelPainter.width / 2, drawHeight + 20));

    // EĞRİLERİ ÇİZ
    for (int c = 0; c < cizgiler.length; c++) {
      if (cizgiler[c].isEmpty) continue;
      
      final linePaint = Paint()..color = renkler[c]..strokeWidth = 2.0..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
      Path path = Path();
      path.moveTo(toPixel(cizgiler[c].first).dx, toPixel(cizgiler[c].first).dy);
      for (int i = 1; i < cizgiler[c].length; i++) {
        path.lineTo(toPixel(cizgiler[c][i]).dx, toPixel(cizgiler[c][i]).dy);
      }
      canvas.drawPath(path, linePaint);
    }

    // AKILLI İMLEÇ
    if (touchOffset != null && touchOffset!.dx >= leftPadding && touchOffset!.dy <= drawHeight) {
      
      Offset? closestPoint;
      double minDistance = double.infinity;
      double closestPx = 0.0;
      double closestPy = 0.0;
      Color tooltipColor = Colors.red; 

      for (int c = 0; c < cizgiler.length; c++) {
        for (var p in cizgiler[c]) {
          double px = leftPadding + ((p.dx - minX) * scaleX);
          double py = drawHeight - ((p.dy - minY) * scaleY);
          
          double dist = pow(px - touchOffset!.dx, 2) + pow(py - touchOffset!.dy, 2).toDouble();
          if (dist < minDistance) {
            minDistance = dist;
            closestPoint = p;
            closestPx = px;
            closestPy = py;
            tooltipColor = renkler[c]; 
          }
        }
      }

      if (closestPoint != null) {
        final crosshairPaint = Paint()..color = tooltipColor.withOpacity(0.5)..strokeWidth = 1.0..style = PaintingStyle.stroke;
        canvas.drawLine(Offset(closestPx, 0), Offset(closestPx, drawHeight), crosshairPaint);
        canvas.drawLine(Offset(leftPadding, closestPy), Offset(size.width, closestPy), crosshairPaint);

        canvas.drawCircle(Offset(closestPx, closestPy), 5.0, Paint()..color = tooltipColor);

        String xValStr = closestPoint.dx.toStringAsFixed(2);
        String yValStr = closestPoint.dy.toStringAsFixed(2);
        
        TextPainter tooltipPainter = TextPainter(
          text: TextSpan(
            text: "X: $xValStr\nY: $yValStr",
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
          ),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
        );
        tooltipPainter.layout();

        double bgWidth = tooltipPainter.width + 12;
        double bgHeight = tooltipPainter.height + 8;
        
        double bgLeft = closestPx + 10;
        double bgTop = closestPy - bgHeight - 10;
        if (bgLeft + bgWidth > size.width) bgLeft = closestPx - bgWidth - 10;
        if (bgTop < 0) bgTop = closestPy + 10;

        Rect bgRect = Rect.fromLTWH(bgLeft, bgTop, bgWidth, bgHeight);
        canvas.drawRRect(RRect.fromRectAndRadius(bgRect, const Radius.circular(6)), Paint()..color = Colors.black87);
        
        tooltipPainter.paint(canvas, Offset(bgLeft + 6, bgTop + 4));
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}