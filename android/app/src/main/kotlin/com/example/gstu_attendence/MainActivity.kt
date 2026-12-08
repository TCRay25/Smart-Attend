package com.example.gstu_attendence

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult as BleScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationManager
import android.net.wifi.ScanResult
import android.net.wifi.WifiManager
import android.net.wifi.rtt.RangingRequest
import android.net.wifi.rtt.RangingResult
import android.net.wifi.rtt.RangingResultCallback
import android.net.wifi.rtt.WifiRttManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import java.util.UUID
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "gstu.smart_attendance/indoor_location"
        private const val PERMISSION_REQUEST_CODE = 4207
        private val SMART_ATTEND_BLE_UUID: UUID =
            UUID.fromString("0000A77E-0000-1000-8000-00805F9B34FB")
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var bleAdvertiser: BluetoothLeAdvertiser? = null
    private var bleAdvertiseCallback: AdvertiseCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapabilities" -> result.success(buildCapabilities())
                    "requestPermissions" -> requestIndoorPermissions(result)
                    "probeIndoorLocation" -> runIndoorProbe(result)
                    "isGoogleMapsConfigured" -> result.success(hasGoogleMapsKey())
                    "openLocationSettings" -> {
                        val intent = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "startBleBeacon" -> {
                        val beaconId = call.argument<String>("beacon_id") ?: ""
                        startBleBeacon(beaconId, result)
                    }
                    "stopBleBeacon" -> {
                        stopBleBeacon()
                        result.success(true)
                    }
                    "scanTeacherBeacon" -> {
                        val beaconId = call.argument<String>("beacon_id") ?: ""
                        val durationMs = (call.argument<Number>("duration_ms")?.toLong() ?: 5000L).coerceIn(1000L, 10000L)
                        scanTeacherBeacon(beaconId, durationMs, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        stopBleBeacon()
        super.onDestroy()
    }

    private fun hasBleAdvertisePermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_ADVERTISE
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun hasBleScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_SCAN
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            hasFineLocationPermission()
        }
    }

    @SuppressLint("MissingPermission")
    private fun startBleBeacon(beaconId: String, result: MethodChannel.Result) {
        if (!hasBleAdvertisePermission()) {
            result.success(mapOf("active" to false, "reason" to "BLE advertise permission not granted"))
            return
        }
        try {
            val btManager = applicationContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            val adapter = btManager?.adapter
            val advertiser = adapter?.bluetoothLeAdvertiser
            if (adapter == null || !adapter.isEnabled || advertiser == null) {
                result.success(mapOf("active" to false, "reason" to "Bluetooth LE advertising unavailable or Bluetooth is off"))
                return
            }
            stopBleBeacon()
            val settings = AdvertiseSettings.Builder()
                .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_MEDIUM)
                .setConnectable(false)
                .build()
            val serviceBytes = beaconId.take(12).toByteArray(Charsets.UTF_8)
            val data = AdvertiseData.Builder()
                .setIncludeDeviceName(false)
                .addServiceUuid(ParcelUuid(SMART_ATTEND_BLE_UUID))
                .addServiceData(ParcelUuid(SMART_ATTEND_BLE_UUID), serviceBytes)
                .build()
            var replied = false
            val cb = object : AdvertiseCallback() {
                override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
                    if (!replied) {
                        replied = true
                        result.success(mapOf("active" to true, "beacon_id" to beaconId))
                    }
                }

                override fun onStartFailure(errorCode: Int) {
                    if (!replied) {
                        replied = true
                        result.success(mapOf("active" to false, "reason" to "BLE advertise failed (code $errorCode)"))
                    }
                }
            }
            bleAdvertiser = advertiser
            bleAdvertiseCallback = cb
            advertiser.startAdvertising(settings, data, cb)
            mainHandler.postDelayed({
                if (!replied) {
                    replied = true
                    result.success(mapOf("active" to true, "beacon_id" to beaconId))
                }
            }, 1000)
        } catch (e: Exception) {
            result.success(mapOf("active" to false, "reason" to (e.message ?: "BLE error")))
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopBleBeacon() {
        try {
            val cb = bleAdvertiseCallback
            if (cb != null && hasBleAdvertisePermission()) {
                bleAdvertiser?.stopAdvertising(cb)
            }
        } catch (_: Exception) {
        } finally {
            bleAdvertiseCallback = null
            bleAdvertiser = null
        }
    }

    @SuppressLint("MissingPermission")
    private fun scanTeacherBeacon(
        expectedBeaconId: String,
        durationMs: Long,
        result: MethodChannel.Result
    ) {
        if (!hasBleScanPermission()) {
            result.success(null)
            return
        }
        try {
            val btManager = applicationContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            val adapter = btManager?.adapter
            val scanner = adapter?.bluetoothLeScanner
            if (adapter == null || !adapter.isEnabled || scanner == null) {
                result.success(null)
                return
            }
            var bestRssi: Int? = null
            var matchedId = expectedBeaconId
            var completed = false
            val filter = ScanFilter.Builder()
                .setServiceUuid(ParcelUuid(SMART_ATTEND_BLE_UUID))
                .build()
            val settings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                .build()
            val callback = object : ScanCallback() {
                override fun onScanResult(callbackType: Int, scanResult: BleScanResult) {
                    val data = scanResult.scanRecord?.getServiceData(ParcelUuid(SMART_ATTEND_BLE_UUID))
                    val foundId = data?.toString(Charsets.UTF_8).orEmpty()
                    if (expectedBeaconId.isEmpty() || foundId == expectedBeaconId.take(12)) {
                        val rssi = scanResult.rssi
                        if (bestRssi == null || rssi > bestRssi!!) {
                            bestRssi = rssi
                            if (foundId.isNotEmpty()) matchedId = foundId
                        }
                    }
                }
            }
            scanner.startScan(listOf(filter), settings, callback)
            mainHandler.postDelayed({
                if (!completed) {
                    completed = true
                    try {
                        scanner.stopScan(callback)
                    } catch (_: Exception) {}
                    if (bestRssi != null) {
                        result.success(mapOf("ble_rssi" to bestRssi!!, "ble_beacon_id" to matchedId))
                    } else {
                        result.success(null)
                    }
                }
            }, durationMs)
        } catch (_: Exception) {
            result.success(null)
        }
    }

    private fun hasGoogleMapsKey(): Boolean {
        return try {
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getApplicationInfo(
                    packageName,
                    PackageManager.ApplicationInfoFlags.of(PackageManager.GET_META_DATA.toLong())
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            }
            val key = appInfo.metaData?.getString("com.google.android.geo.API_KEY")?.trim().orEmpty()
            key.isNotEmpty() && !key.startsWith("YOUR_")
        } catch (_: Exception) {
            false
        }
    }

    private fun requiredPermissions(): Array<String> {
        val list = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            list.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            list.add(Manifest.permission.BLUETOOTH_ADVERTISE)
            list.add(Manifest.permission.BLUETOOTH_SCAN)
            list.add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        return list.toTypedArray()
    }

    private fun hasFineLocationPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasNearbyWifiPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.NEARBY_WIFI_DEVICES
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun buildCapabilities(): Map<String, Any> {
        val pm = packageManager
        val wifiSupported = pm.hasSystemFeature(PackageManager.FEATURE_WIFI)
        val rttSupported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            pm.hasSystemFeature(PackageManager.FEATURE_WIFI_RTT)
        val locationSupported = pm.hasSystemFeature(PackageManager.FEATURE_LOCATION)

        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
        val wifiEnabled = wifiManager?.isWifiEnabled == true

        val locationManager = applicationContext.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        val locationEnabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            locationManager?.isLocationEnabled == true
        } else {
            locationManager?.isProviderEnabled(LocationManager.GPS_PROVIDER) == true ||
                locationManager?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) == true
        }

        val sensorManager = applicationContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val barometerSupported = sensorManager?.getDefaultSensor(Sensor.TYPE_PRESSURE) != null

        val fineGranted = hasFineLocationPermission()
        val nearbyGranted = hasNearbyWifiPermission()

        val reasons = mutableListOf<String>()
        if (!wifiSupported) reasons.add("Wi-Fi hardware unavailable")
        if (!wifiEnabled) reasons.add("Wi-Fi is turned off")
        if (!rttSupported) reasons.add("Wi-Fi RTT (802.11mc) not supported by this phone")
        if (!locationEnabled) reasons.add("Device Location service is disabled")
        if (!fineGranted) reasons.add("Precise location permission not granted")

        return mapOf(
            "platform" to "android",
            "wifi_supported" to wifiSupported,
            "wifi_enabled" to wifiEnabled,
            "rtt_supported" to rttSupported,
            "location_supported" to locationSupported,
            "location_enabled" to locationEnabled,
            "location_permission_granted" to fineGranted,
            "nearby_wifi_permission_granted" to nearbyGranted,
            "bluetooth_scan_permission_granted" to hasBleScanPermission(),
            "barometer_supported" to barometerSupported,
            "limitation_reason" to reasons.joinToString("; ")
        )
    }

    private fun requestIndoorPermissions(result: MethodChannel.Result) {
        val perms = requiredPermissions()
        val allGranted = perms.all {
            ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
        }
        if (allGranted) {
            result.success(buildCapabilities())
            return
        }
        pendingPermissionResult?.error("cancelled", "Superseded by new permission request", null)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, perms, PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == PERMISSION_REQUEST_CODE) {
            val callback = pendingPermissionResult
            pendingPermissionResult = null
            callback?.success(buildCapabilities())
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    @SuppressLint("MissingPermission")
    private fun runIndoorProbe(result: MethodChannel.Result) {
        val capabilities = buildCapabilities()
        if (!hasFineLocationPermission()) {
            result.error("permission_denied", "Precise location permission is required for indoor detection.", null)
            return
        }

        val notes = mutableListOf<String>()
        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
        val locationManager = applicationContext.getSystemService(Context.LOCATION_SERVICE) as? LocationManager

        // Coarse GPS / Network fix
        var bestLocation: Location? = null
        try {
            val providers = locationManager?.getProviders(true) ?: emptyList()
            for (provider in providers) {
                val loc = locationManager?.getLastKnownLocation(provider) ?: continue
                if (bestLocation == null || loc.accuracy < bestLocation.accuracy) {
                    bestLocation = loc
                }
            }
        } catch (_: SecurityException) {
            notes.add("Location read denied")
        }

        // Wi-Fi connected info + scan results
        var connectedBssid = ""
        var connectedSsid = ""
        var connectedRssi: Int? = null
        var scanResults: List<ScanResult> = emptyList()

        if (wifiManager != null && wifiManager.isWifiEnabled) {
            try {
                @Suppress("DEPRECATION")
                val conn = wifiManager.connectionInfo
                if (conn != null) {
                    val bssid = conn.bssid ?: ""
                    if (bssid.isNotEmpty() && bssid != "02:00:00:00:00:00") {
                        connectedBssid = bssid.lowercase()
                        connectedSsid = (conn.ssid ?: "").replace("\"", "")
                        connectedRssi = conn.rssi
                    }
                }
                @Suppress("DEPRECATION")
                val scanTriggered = wifiManager.startScan()
                if (!scanTriggered) {
                    notes.add("Wi-Fi active scan throttled by Android; using latest cached scan")
                }
                scanResults = wifiManager.scanResults ?: emptyList()
            } catch (_: SecurityException) {
                notes.add("Wi-Fi scan permission denied")
            }
        } else {
            notes.add("Wi-Fi disabled or unavailable")
        }

        readBarometerOnce { pressureHpa ->
            val rttSupported = capabilities["rtt_supported"] == true
            val rttResponders = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && rttSupported) {
                scanResults.filter { it.is80211mcResponder }
            } else {
                emptyList()
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && rttSupported && rttResponders.isNotEmpty()) {
                val rttManager = applicationContext.getSystemService(Context.WIFI_RTT_RANGING_SERVICE) as? WifiRttManager
                if (rttManager != null && rttManager.isAvailable) {
                    val maxPeers = RangingRequest.getMaxPeers()
                    val peers = rttResponders.take(maxPeers)
                    val request = RangingRequest.Builder().addAccessPoints(peers).build()
                    try {
                        rttManager.startRanging(request, mainExecutor, object : RangingResultCallback() {
                            override fun onRangingFailure(code: Int) {
                                notes.add("Wi-Fi RTT ranging failed (code $code); falling back to RSSI scan")
                                finishProbeResult(
                                    result,
                                    bestLocation,
                                    pressureHpa,
                                    connectedBssid,
                                    connectedSsid,
                                    connectedRssi,
                                    scanResults,
                                    emptyMap(),
                                    notes
                                )
                            }

                            override fun onRangingResults(results: MutableList<RangingResult>) {
                                val rttMap = mutableMapOf<String, RangingResult>()
                                for (r in results) {
                                    if (r.status == RangingResult.STATUS_SUCCESS && r.macAddress != null) {
                                        rttMap[r.macAddress.toString().lowercase()] = r
                                    }
                                }
                                finishProbeResult(
                                    result,
                                    bestLocation,
                                    pressureHpa,
                                    connectedBssid,
                                    connectedSsid,
                                    connectedRssi,
                                    scanResults,
                                    rttMap,
                                    notes
                                )
                            }
                        })
                        return@readBarometerOnce
                    } catch (e: Exception) {
                        notes.add("Wi-Fi RTT exception: ${e.message}")
                    }
                }
            } else if (!rttSupported) {
                notes.add("Device does not support 802.11mc RTT")
            } else if (scanResults.isNotEmpty() && rttResponders.isEmpty()) {
                notes.add("No 802.11mc RTT responders detected among nearby Wi-Fi APs")
            }

            finishProbeResult(
                result,
                bestLocation,
                pressureHpa,
                connectedBssid,
                connectedSsid,
                connectedRssi,
                scanResults,
                emptyMap(),
                notes
            )
        }
    }

    private fun readBarometerOnce(callback: (Double?) -> Unit) {
        val sensorManager = applicationContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val pressureSensor = sensorManager?.getDefaultSensor(Sensor.TYPE_PRESSURE)
        if (sensorManager == null || pressureSensor == null) {
            callback(null)
            return
        }
        var completed = false
        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                if (completed) return
                completed = true
                sensorManager.unregisterListener(this)
                callback(event.values.firstOrNull()?.toDouble())
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        sensorManager.registerListener(listener, pressureSensor, SensorManager.SENSOR_DELAY_NORMAL)
        mainHandler.postDelayed({
            if (!completed) {
                completed = true
                sensorManager.unregisterListener(listener)
                callback(null)
            }
        }, 350)
    }

    @SuppressLint("NewApi")
    private fun finishProbeResult(
        result: MethodChannel.Result,
        location: Location?,
        pressureHpa: Double?,
        connectedBssid: String,
        connectedSsid: String,
        connectedRssi: Int?,
        scanResults: List<ScanResult>,
        rttMap: Map<String, RangingResult>,
        notes: List<String>
    ) {
        val wifiSamples = scanResults.map { sr ->
            val bssid = (sr.BSSID ?: "").lowercase()
            val rtt = rttMap[bssid]
            val isRtt = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && sr.is80211mcResponder
            val map = mutableMapOf<String, Any>(
                "bssid" to bssid,
                "ssid" to sr.SSID.orEmpty(),
                "rssi" to sr.level,
                "frequency_mhz" to sr.frequency,
                "is_80211mc_responder" to isRtt
            )
            if (rtt != null) {
                map["rtt_distance_mm"] = rtt.distanceMm
                map["rtt_std_dev_mm"] = rtt.distanceStdDevMm
            }
            map
        }

        val payload = mutableMapOf<String, Any>(
            "connected_bssid" to connectedBssid,
            "connected_ssid" to connectedSsid,
            "wifi_samples" to wifiSamples,
            "limitation_note" to notes.joinToString("; ")
        )
        if (location != null) {
            val isMock = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                location.isMock
            } else {
                @Suppress("DEPRECATION")
                location.isFromMockProvider
            }
            payload["latitude"] = location.latitude
            payload["longitude"] = location.longitude
            payload["gps_accuracy_m"] = location.accuracy.toDouble()
            payload["is_mock_location"] = isMock
        }
        if (pressureHpa != null) {
            payload["pressure_hpa"] = pressureHpa
        }
        if (connectedRssi != null) {
            payload["connected_rssi"] = connectedRssi
        }
        result.success(payload)
    }
}
