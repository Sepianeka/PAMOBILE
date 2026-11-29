import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Chatbot edukasi memakai Gemini API.
/// Jalankan dengan: flutter run --dart-define=GEMINI_KEY=kunci_kamu
/// Tanpa key, aplikasi memakai jawaban contoh supaya demo tetap jalan.
class AiService {
  // Model dicoba berurutan jika model sebelumnya tidak tersedia/gagal.
  static const _models = [
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
  ];
  static const _buildKey = String.fromEnvironment('GEMINI_KEY');
  static String _runtimeKey = '';
  static bool _runtimeConfigured = false;

  // Gunakan key yang disetel di aplikasi jika ada; selain itu gunakan key build.
  static String get activeKey => _runtimeConfigured ? _runtimeKey : _buildKey;
  static bool get hasKey => activeKey.isNotEmpty;

  // Memuat key Gemini opsional yang pernah disimpan pada perangkat.
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey('gemini_api_key')) {
      _runtimeConfigured = true;
      _runtimeKey = prefs.getString('gemini_api_key')?.trim() ?? '';
    }
  }

  // Menyimpan key yang dimasukkan pengguna tanpa menaruhnya di kode sumber.
  static Future<void> setKey(String key) async {
    _runtimeKey = key.trim();
    final prefs = await SharedPreferences.getInstance();
    _runtimeConfigured = true;
    await prefs.setString('gemini_api_key', _runtimeKey);
  }

  static Future<void> clearKey() => setKey('');

  static const _system =
      'Kamu CoinWise Tutor, asisten edukasi keuangan dan kripto untuk pelajar '
      'dan mahasiswa Indonesia. Jawab dalam bahasa Indonesia yang ringkas, '
      'pakai analogi sederhana, maksimal 120 kata. Jangan memberi saran '
      'investasi pribadi; ingatkan bahwa ini bersifat edukasi.';

  // Mengirim pertanyaan ke Gemini dan mengembalikan teks jawaban untuk chat.
  static Future<String> ask(String question) async {
    if (!hasKey) {
      // Mode contoh dipakai hanya jika API key tidak tersedia.
      return 'Mode contoh (belum ada GEMINI_KEY). Blockchain adalah buku catatan '
          'digital yang disalin ke banyak komputer. Tiap halaman (blok) terkunci '
          'dengan hash ke halaman sebelumnya, jadi mengubah satu catatan akan '
          'ketahuan. Ini hanya edukasi, bukan saran investasi.';
    }
    var lastFailure = 'Model Gemini tidak mengembalikan jawaban.';
    for (final model in _models) {
      try {
        final key = activeKey;
        final response = await http
            .post(
              Uri.parse(
                  'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': key,
              },
              body: jsonEncode({
                // Instruksi membatasi bahasa, gaya, dan konteks jawaban chatbot.
                'systemInstruction': {
                  'parts': [
                    {'text': _system}
                  ]
                },
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': question}
                    ]
                  }
                ],
                'generationConfig': {
                  'temperature': 0.7,
                  'maxOutputTokens': 500,
                },
              }),
            )
            .timeout(const Duration(seconds: 20));
        final payload = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode != 200) {
          final error = payload['error'] as Map<String, dynamic>?;
          final message = error?['message'] as String?;
          lastFailure = message == null || message.isEmpty
              ? 'HTTP ${response.statusCode}'
              : 'HTTP ${response.statusCode}: $message';

          // Authentication and permission errors will also affect every model.
          if (response.statusCode == 401 || response.statusCode == 403) {
            return 'Gemini gagal: $lastFailure. Periksa API key dan izinnya.';
          }
          continue;
        }

        final candidates = payload['candidates'] as List<dynamic>?;
        final content = candidates != null && candidates.isNotEmpty
            ? candidates.first as Map<String, dynamic>?
            : null;
        final parts = (content?['content'] as Map<String, dynamic>?)?['parts']
            as List<dynamic>?;
        final text = parts
            ?.whereType<Map<String, dynamic>>()
            .where((part) => part['text'] is String)
            .map((part) => part['text'] as String)
            .join('\n')
            .trim();
        if (text != null && text.isNotEmpty) return text;
        lastFailure = 'model tidak mengembalikan teks.';
      } on TimeoutException {
        lastFailure = 'waktu koneksi habis.';
      } on http.ClientException catch (error) {
        lastFailure = 'masalah jaringan: $error';
      } on FormatException {
        lastFailure = 'respons API tidak terbaca.';
      } on TypeError {
        lastFailure = 'format respons API tidak sesuai.';
      }
    }
    return 'Semua model Gemini gagal dicoba '
        '(${_models.join(', ')}). Terakhir: $lastFailure';
  }
}
