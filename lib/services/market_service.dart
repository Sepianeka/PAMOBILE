import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import 'db_helper.dart';

class MarketResult {
  final List<Coin> coins;
  final bool live;
  const MarketResult(this.coins, this.live);
}

/// Mengambil harga kripto dari CoinGecko dan menyediakan cache/contoh saat offline.
/// API key (opsional): flutter run --dart-define=COINGECKO_KEY=xxxx
class MarketService {
  // Daftar aset yang diminta dari API.
  static const _ids = 'bitcoin,ethereum,solana,binancecoin,ripple,dogecoin';
  static List<Coin>? _cache;

  // API key demo opsional; tanpa key, permintaan tetap dicoba tanpa header khusus.
  static Map<String, String> get _headers {
    const k = String.fromEnvironment('COINGECKO_KEY');
    return k.isEmpty ? {} : {'x-cg-demo-api-key': k};
  }

  static List<Coin> get cached => _cache ?? MockData.coins;

  // Mengubah JSON dari CoinGecko menjadi objek Coin yang dipakai layar aplikasi.
  static List<Coin> _parse(String body) => (jsonDecode(body) as List)
      .map((e) => Coin.fromJson(Map<String, dynamic>.from(e)))
      .toList();

  static Future<MarketResult> fetchCoins() async {
    try {
      final uri = Uri.parse(
          'https://api.coingecko.com/api/v3/coins/markets?vs_currency=idr&ids=$_ids&order=market_cap_desc');
      final r = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final list = _parse(r.body);
      if (list.isEmpty) throw Exception('kosong');
      _cache = list;
      await DbHelper.instance
          .putCache('coins', r.body); // simpan untuk mode offline
      return MarketResult(list, true);
    } catch (_) {
      // Jika jaringan/API gagal, gunakan data tersimpan; bila belum ada, tampilkan contoh.
      final saved = await DbHelper.instance.getCache('coins');
      if (saved != null) {
        try {
          _cache = _parse(saved);
          return MarketResult(_cache!, false);
        } catch (_) {}
      }
      return MarketResult(cached, false);
    }
  }

  /// Daftar harga untuk grafik. [days] = rentang hari.
  static Future<List<double>> fetchChart(Coin coin, int days) async {
    try {
      final uri = Uri.parse(
          'https://api.coingecko.com/api/v3/coins/${coin.id}/market_chart?vs_currency=idr&days=$days');
      final r = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final prices = (jsonDecode(r.body)['prices'] as List)
          .map<double>((e) => (e[1] as num).toDouble())
          .toList();
      if (prices.length < 2) throw Exception('data kurang');
      return prices;
    } catch (_) {
      // Grafik contoh (acak tetap per koin) agar tampilan tetap hidup saat offline.
      final rnd = Random(coin.id.hashCode + days);
      var v = coin.price * 0.97;
      return List.generate(48, (i) {
        v += coin.price * (rnd.nextDouble() - 0.46) * 0.01;
        return v;
      });
    }
  }
}
