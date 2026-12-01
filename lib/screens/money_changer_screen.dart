import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../theme/app_theme.dart';
import '../widgets/widgets.dart';

class _Place {
  final String name;
  final String address;
  final String? hours;
  final LatLng position;

  const _Place({
    required this.name,
    required this.address,
    required this.position,
    this.hours,
  });
}

class MoneyChangerScreen extends StatefulWidget {
  const MoneyChangerScreen({super.key});

  @override
  State<MoneyChangerScreen> createState() => _MoneyChangerScreenState();
}

// GetX mengelola state reaktif lokasi GPS dan hasil pencarian LBS.
class MoneyChangerController extends GetxController {
  static const searchRadiusMeters = 50000;
  static const _overpassUris = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  // .obs/Rxn membuat perubahan lokasi dan status otomatis terpantau oleh Obx.
  final userPosition = Rxn<LatLng>();
  final places = <_Place>[].obs;
  final loadingLocation = true.obs;
  final loadingPlaces = false.obs;
  final error = Rxn<String>();
  final MapController mapController = MapController();

  @override
  void onInit() {
    super.onInit();
    locateAndSearch();
  }

  @override
  void onClose() {
    mapController.dispose();
    super.onClose();
  }

  Future<void> locateAndSearch() async {
    loadingLocation.value = true;
    error.value = null;

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Aktifkan layanan lokasi/GPS di pengaturan HP.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw Exception(
            'Izin lokasi ditolak. Izinkan akses lokasi untuk CoinWise.');
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception(
            'Izin lokasi ditolak permanen. Aktifkan izin lokasi CoinWise di Pengaturan HP.');
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
      final userPosition = LatLng(position.latitude, position.longitude);

      if (isClosed) return;
      this.userPosition.value = userPosition;
      loadingLocation.value = false;
      loadingPlaces.value = true;

      final foundPlaces = await _fetchPlaces(userPosition);
      if (isClosed) return;
      places.assignAll(foundPlaces);
      loadingPlaces.value = false;
      _focusNearestPlace(foundPlaces);
    } catch (error) {
      if (isClosed) return;
      loadingLocation.value = false;
      loadingPlaces.value = false;
      this.error.value = error is Exception
          ? error.toString().replaceFirst('Exception: ', '')
          : 'Lokasi atau data money changer gagal dimuat: $error';
    }
  }

  Future<List<_Place>> _fetchPlaces(LatLng center) async {
    final query = '''
[out:json][timeout:20];
(
  nwr(around:$searchRadiusMeters,${center.latitude},${center.longitude})["shop"="currency_exchange"];
  nwr(around:$searchRadiusMeters,${center.latitude},${center.longitude})["amenity"="bureau_de_change"];
  nwr(around:$searchRadiusMeters,${center.latitude},${center.longitude})["amenity"="money_exchange"];
  nwr(around:$searchRadiusMeters,${center.latitude},${center.longitude})["currency:exchange"="yes"];
);
out center tags;
''';

    for (final uriString in _overpassUris) {
      try {
        final response = await http.post(
          Uri.parse(uriString),
          headers: const {
            'Content-Type': 'application/x-www-form-urlencoded',
            'User-Agent': 'CoinWise/1.0 (educational mobile app)',
          },
          body: {'data': query},
        ).timeout(const Duration(seconds: 25));

        if (response.statusCode != 200) {
          continue;
        }

        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final elements = json['elements'] as List<dynamic>? ?? [];
        final placesById = <String, _Place>{};

        for (final element in elements) {
          final item = Map<String, dynamic>.from(element as Map);
          final tags = Map<String, dynamic>.from(item['tags'] as Map? ?? {});
          final coordinates = item['type'] == 'node'
              ? item
              : Map<String, dynamic>.from(item['center'] as Map? ?? {});
          final latitude = coordinates['lat'];
          final longitude = coordinates['lon'];
          if (latitude is! num || longitude is! num) continue;

          final street = tags['addr:street'] as String?;
          final houseNumber = tags['addr:housenumber'] as String?;
          final city = tags['addr:city'] as String?;
          final address = [
            if (street != null && street.isNotEmpty)
              [street, houseNumber]
                  .whereType<String>()
                  .where((part) => part.isNotEmpty)
                  .join(' '),
            if (city != null && city.isNotEmpty) city,
          ].join(', ');

          final id = '${item['type']}/${item['id']}';
          placesById[id] = _Place(
            name: (tags['name'] as String?)?.trim().isNotEmpty == true
                ? (tags['name'] as String).trim()
                : 'Money changer tanpa nama',
            address: address.isEmpty
                ? 'Alamat tidak tercantum di OpenStreetMap'
                : address,
            hours: tags['opening_hours'] as String?,
            position: LatLng(latitude.toDouble(), longitude.toDouble()),
          );
        }

        final places = placesById.values.toList()
          ..sort((a, b) => _distance(center, a.position)
              .compareTo(_distance(center, b.position)));
        return places;
      } on Exception {
        continue;
      }
    }

    throw Exception(
        'Server pencarian tempat sedang tidak tersedia. Coba lagi beberapa saat.');
  }

  double _distance(LatLng from, LatLng to) => Geolocator.distanceBetween(
        from.latitude,
        from.longitude,
        to.latitude,
        to.longitude,
      );

  String distanceLabel(LatLng position) {
    final distance = _distance(userPosition.value!, position);
    return distance < 1000
        ? '${distance.round()} m'
        : '${(distance / 1000).toStringAsFixed(1)} km';
  }

  void _focusNearestPlace([List<_Place>? foundPlaces]) {
    final center = userPosition.value;
    final availablePlaces = foundPlaces ?? places;
    if (availablePlaces.isEmpty) return;
    final nearest = availablePlaces.first;
    if (center == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isClosed) return;
      mapController.fitCamera(
        CameraFit.coordinates(
          coordinates: [center, nearest.position],
          padding: const EdgeInsets.all(64),
          maxZoom: 16,
          minZoom: 8,
        ),
      );
    });
  }
}

class _MoneyChangerScreenState extends State<MoneyChangerScreen> {
  @override
  Widget build(BuildContext context) {
    // GetBuilder menyediakan controller; Obx memperbarui UI saat state Rx berubah.
    return GetBuilder<MoneyChangerController>(
      init: MoneyChangerController(),
      builder: (controller) => Obx(() => _buildScreen(context, controller)),
    );
  }

  Widget _buildScreen(BuildContext context, MoneyChangerController controller) {
    final center = controller.userPosition.value;
    final places = [...controller.places];
    if (center != null) {
      places.sort((a, b) => controller._distance(center, a.position).compareTo(
            controller._distance(center, b.position),
          ));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Money Changer Terdekat'),
        actions: [
          IconButton(
            tooltip: 'Fokus ke money changer terdekat',
            onPressed: controller.places.isEmpty
                ? null
                : () => controller._focusNearestPlace(controller.places),
            icon: const Icon(Icons.my_location),
          ),
          IconButton(
            tooltip: 'Perbarui lokasi dan tempat',
            onPressed: controller.loadingLocation.value ||
                    controller.loadingPlaces.value
                ? null
                : controller.locateAndSearch,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 5,
            child: center == null
                ? _locationStatus(controller)
                : FlutterMap(
                    key: ValueKey('${center.latitude}_${center.longitude}'),
                    mapController: controller.mapController,
                    options: MapOptions(
                      initialCenter: center,
                      initialZoom:
                          MoneyChangerController.searchRadiusMeters >= 50000
                              ? 10
                              : 12,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.coinwise',
                      ),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: center,
                            radius: MoneyChangerController.searchRadiusMeters
                                .toDouble(),
                            useRadiusInMeter: true,
                            color: AppColors.teal.withValues(alpha: 0.08),
                            borderStrokeWidth: 2,
                            borderColor: AppColors.teal.withValues(alpha: 0.7),
                          ),
                        ],
                      ),
                      if (places.isNotEmpty)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: [center, places.first.position],
                              color: AppColors.tealDark,
                              borderColor: Colors.white,
                              borderStrokeWidth: 2,
                              strokeWidth: 3,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: center,
                            width: 30,
                            height: 30,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.blue,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 3),
                              ),
                            ),
                          ),
                          for (var i = 0; i < places.length; i++)
                            Marker(
                              point: places[i].position,
                              width: i == 0 ? 92 : 44,
                              height: i == 0 ? 68 : 44,
                              alignment: Alignment.topCenter,
                              child: i == 0
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppColors.tealDark,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: const Text(
                                            'TERDEKAT',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.location_on,
                                          color: AppColors.tealDark,
                                          size: 44,
                                        ),
                                      ],
                                    )
                                  : const Icon(
                                      Icons.location_on,
                                      color: AppColors.danger,
                                      size: 40,
                                    ),
                            ),
                        ],
                      ),
                      const RichAttributionWidget(
                        attributions: [
                          TextSourceAttribution('© OpenStreetMap contributors')
                        ],
                      ),
                    ],
                  ),
          ),
          Expanded(
            flex: 5,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  controller.loadingPlaces.value
                      ? 'Mencari money changer...'
                      : '${places.length} Money Changer di Sekitar',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
                Text(
                  center == null
                      ? 'Lokasi GPS belum tersedia.'
                      : 'Lokasi GPS aktif • Data tempat dari OpenStreetMap dalam radius ${MoneyChangerController.searchRadiusMeters ~/ 1000} km.',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
                if (controller.loadingPlaces.value) ...[
                  const SizedBox(height: 14),
                  const Center(child: CircularProgressIndicator()),
                ],
                if (controller.error.value != null) ...[
                  const SizedBox(height: 10),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(controller.error.value!,
                            style: const TextStyle(color: AppColors.danger)),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: controller.loadingLocation.value ||
                                  controller.loadingPlaces.value
                              ? null
                              : controller.locateAndSearch,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                ],
                if (center != null &&
                    !controller.loadingPlaces.value &&
                    controller.error.value == null &&
                    places.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text(
                      'Belum ada money changer yang terdaftar di OpenStreetMap dalam radius ini. Data dapat berbeda menurut area.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                for (var i = 0; i < places.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (i == 0)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.tealSoft,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Text(
                                'BUKTI MONEY CHANGER TERDEKAT',
                                style: TextStyle(
                                  color: AppColors.tealDark,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          Text(places[i].name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(places[i].address,
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 12)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.directions_walk,
                                  size: 16, color: AppColors.tealDark),
                              Text(
                                  ' ${controller.distanceLabel(places[i].position)}'),
                            ],
                          ),
                          if (places[i].hours != null)
                            Text('Jam buka: ${places[i].hours}',
                                style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationStatus(MoneyChangerController controller) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.loadingLocation.value)
                const CircularProgressIndicator()
              else
                const Icon(Icons.location_off,
                    size: 40, color: AppColors.muted),
              const SizedBox(height: 12),
              Text(
                controller.loadingLocation.value
                    ? 'Mencari lokasi GPS...'
                    : (controller.error.value ?? 'Lokasi belum tersedia.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
              if (!controller.loadingLocation.value) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: controller.locateAndSearch,
                  icon: const Icon(Icons.my_location),
                  label: const Text('Aktifkan / coba lagi'),
                ),
              ],
            ],
          ),
        ),
      );
}
