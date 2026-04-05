package com.yegnshare.yegnshare

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pDeviceList
import android.net.wifi.p2p.WifiP2pInfo
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.yegnshare.wifi_direct"
    private var channel: MethodChannel? = null
    private var wifiP2pManager: WifiP2pManager? = null
    private var channelForManager: WifiP2pManager.Channel? = null
    private var wifiReceiver: WifiDirectReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel?.setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }

        wifiP2pManager = getSystemService(Context.WIFI_P2P_SERVICE) as WifiP2pManager
        channelForManager = wifiP2pManager?.initialize(this, Looper.getMainLooper()) {
        }

        wifiReceiver = WifiDirectReceiver()
        
        val filter = IntentFilter().apply {
            addAction(WifiP2pManager.WIFI_P2P_STATE_CHANGED_ACTION)
            addAction(WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION)
            addAction(WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION)
            addAction(WifiP2pManager.WIFI_P2P_THIS_DEVICE_CHANGED_ACTION)
        }
        registerReceiver(wifiReceiver, filter)
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initialize" -> result.success(true)
            "startDiscovery" -> startDiscovery(result)
            "stopDiscovery" -> result.success(true)
            "connectToDevice" -> {
                val macAddress = call.argument<String>("macAddress")
                val isGroupOwner = call.argument<Boolean>("isGroupOwner")
                connectToDevice(macAddress ?: "", isGroupOwner ?: false, result)
            }
            "startHotspot" -> {
                val ssid = call.argument<String>("ssid")
                val password = call.argument<String>("password")
                startHotspot(ssid, password, result)
            }
            "disconnect" -> disconnect(result)
            "log" -> {
                val msg = call.arguments as String
                android.util.Log.d("YegnShare", msg)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun startDiscovery(result: MethodChannel.Result) {
        if (ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            result.error("PERMISSION_DENIED", "Location permission required", null)
            return
        }
        
        wifiP2pManager?.requestPeers(channelForManager) { peers: WifiP2pDeviceList? ->
            val deviceList = mutableListOf<Map<String, Any>>()
            peers?.deviceList?.forEach { device ->
                deviceList.add(mapOf(
                    "deviceName" to device.deviceName,
                    "macAddress" to device.deviceAddress,
                    "isGroupOwner" to (device.isGroupOwner),
                    "port" to 8888
                ))
            }
            channel?.invokeMethod("onDevicesFound", deviceList)
            result.success(true)
        }
    }

    private fun connectToDevice(macAddress: String, isGroupOwner: Boolean, result: MethodChannel.Result) {
        if (ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            result.error("PERMISSION_DENIED", "Location permission required", null)
            return
        }

        val config = WifiP2pConfig().apply {
            deviceAddress = macAddress
        }

        wifiP2pManager?.connect(channelForManager, config, object : WifiP2pManager.ActionListener {
            override fun onSuccess() {
                channel?.invokeMethod("onConnectionChanged", mapOf("status" to 2))
                result.success(true)
            }

            override fun onFailure(reason: Int) {
                channel?.invokeMethod("onConnectionChanged", mapOf("status" to 4))
                result.error("CONNECTION_FAILED", "Failed to connect: $reason", null)
            }
        })
    }

    private fun startHotspot(ssid: String?, password: String?, result: MethodChannel.Result) {
        val wifiManager = getSystemService(Context.WIFI_SERVICE) as android.net.wifi.WifiManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            wifiManager.startLocalOnlyHotspot(object : android.net.wifi.WifiManager.LocalOnlyHotspotCallback() {
                override fun onStarted(reservation: android.net.wifi.WifiManager.LocalOnlyHotspotReservation) {
                    super.onStarted(reservation)
                    
                    var ssid: String? = null
                    var passphrase: String? = null
                    
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        val config = reservation.softApConfiguration
                        ssid = config.ssid
                        passphrase = config.passphrase
                    } else {
                        @Suppress("DEPRECATION")
                        val config = reservation.wifiConfiguration
                        ssid = config?.SSID
                        passphrase = config?.preSharedKey
                    }
                    
                    result.success(mapOf(
                        "ssid" to ssid,
                        "password" to passphrase
                    ))
                }

                override fun onStopped() {
                    super.onStopped()
                }

                override fun onFailed(reason: Int) {
                    super.onFailed(reason)
                    result.error("HOTSPOT_FAILED", "Failed starting hotspot: $reason", null)
                }
            }, android.os.Handler(Looper.getMainLooper()))
        } else {
            result.error("VERSION_NOT_SUPPORTED", "Local hotspot requires Android 8+", null)
        }
    }

    private fun disconnect(result: MethodChannel.Result) {
        wifiP2pManager?.removeGroup(channelForManager, object : WifiP2pManager.ActionListener {
            override fun onSuccess() {
                channel?.invokeMethod("onConnectionChanged", mapOf("status" to 0))
                result.success(true)
            }

            override fun onFailure(reason: Int) {
                result.success(false)
            }
        })
    }

    override fun onDestroy() {
        super.onDestroy()
        try {
            wifiReceiver?.let { unregisterReceiver(it) }
        } catch (e: Exception) {
        }
    }

    inner class WifiDirectReceiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION -> {
                    if (ActivityCompat.checkSelfPermission(this@MainActivity, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
                        wifiP2pManager?.requestPeers(channelForManager) { peers ->
                            val deviceList = mutableListOf<Map<String, Any>>()
                            peers?.deviceList?.forEach { device ->
                                deviceList.add(mapOf(
                                    "deviceName" to device.deviceName,
                                    "macAddress" to device.deviceAddress,
                                    "isGroupOwner" to device.isGroupOwner,
                                    "port" to 8888
                                ))
                            }
                            channel?.invokeMethod("onDevicesFound", deviceList)
                        }
                    }
                }
                WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION -> {
                    val wifiP2pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(WifiP2pManager.EXTRA_WIFI_P2P_INFO, WifiP2pInfo::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(WifiP2pManager.EXTRA_WIFI_P2P_INFO)
                    }
                    wifiP2pInfo?.let { info ->
                        if (info.groupFormed) {
                            val ip = info.groupOwnerAddress?.hostAddress
                            channel?.invokeMethod("onConnectionChanged", mapOf(
                                "status" to 3,
                                "ownerIp" to ip,
                                "isGroupOwner" to info.isGroupOwner
                            ))
                        } else {
                            channel?.invokeMethod("onConnectionChanged", mapOf("status" to 0))
                        }
                    }
                }
            }
        }
    }
}
