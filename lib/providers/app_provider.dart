import 'package:flutter/foundation.dart';
import '../models/device_model.dart';
import '../services/wifi_direct_service.dart';
import '../services/windows_service.dart';
import 'dart:io';

class AppProvider extends ChangeNotifier {
  final WifiDirectService _wifiService = WifiDirectService();
  final WindowsWifiService _windowsService = WindowsWifiService();

  List<WifiDevice> _devices = [];
  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  TransferProgress? _currentTransfer;
  bool _isHotspotMode = false;
  String _hotspotSsid = '';
  String _hotspotPassword = '';
  String _serverIp = '';
  List<String> _scanResults = [];
  bool _isWindows = Platform.isWindows;

  List<WifiDevice> get devices => _devices;
  ConnectionStatus get connectionStatus => _connectionStatus;
  TransferProgress? get currentTransfer => _currentTransfer;
  bool get isHotspotMode => _isHotspotMode;
  String get hotspotSsid => _hotspotSsid;
  String get hotspotPassword => _hotspotPassword;
  String get serverIp => _serverIp;
  List<String> get scanResults => _scanResults;
  bool get isWindows => _isWindows;

  bool _isReceiveMode = false;
  bool get isReceiveMode => _isReceiveMode;

  AppProvider() {
    _initStreams();
  }

  void _initStreams() {
    _wifiService.devicesStream.listen((devices) {
      _devices = devices;
      notifyListeners();
    });

    _wifiService.connectionStream.listen((status) {
      _connectionStatus = status;
      notifyListeners();
    });

    _wifiService.transferStream.listen((transfer) {
      _currentTransfer = transfer;
      notifyListeners();
    });
  }

  Future<void> initialize() async {
    await _wifiService.initialize();
    if (Platform.isWindows) {
      await updateWindowsIP();
    }
  }

  Future<void> updateWindowsIP() async {
    final ip = await _windowsService.getLocalIP();
    if (ip != null) {
      _serverIp = ip;
      notifyListeners();
    }
  }

  Future<void> scanWindowsWifi() async {
    _scanResults = await _windowsService.scanHotspots();
    notifyListeners();
  }

  Future<bool> connectToWindowsHotspot(String ssid, String password) async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();
    
    final success = await _windowsService.connectToHotspot(ssid, password);
    if (success) {
      _connectionStatus = ConnectionStatus.connected;
      // Wait for network assignment
      await Future.delayed(const Duration(seconds: 3));
      await updateWindowsIP();
      _serverIp = '192.168.43.1'; // Standard Android hotspot host IP
      return true;
    } else {
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }
  }

  Future<void> startDiscovery() async {
    if (Platform.isWindows) {
      scanWindowsWifi();
    } else {
      await _wifiService.startDiscovery();
    }
  }

  bool _isWaitingForPhone = false;
  bool get isWaitingForPhone => _isWaitingForPhone;

  void generatePCConfig() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = DateTime.now().millisecondsSinceEpoch;
    _hotspotSsid = 'Yegn_${(random % 10000).toString()}';
    _hotspotPassword = List.generate(10, (index) => chars[(random + index) % chars.length]).join();
    _isWaitingForPhone = true;
    _autoConnectToMyHotspot();
    notifyListeners();
  }

  Future<void> _autoConnectToMyHotspot() async {
    while (_isWaitingForPhone && _connectionStatus != ConnectionStatus.connected) {
      await scanWindowsWifi();
      if (_scanResults.contains(_hotspotSsid)) {
        final success = await connectToWindowsHotspot(_hotspotSsid, _hotspotPassword);
        if (success) {
          _isWaitingForPhone = false;
          _hotspotSsid = ''; // Clear after connect
          break;
        }
      }
      await Future.delayed(const Duration(seconds: 5));
    }
  }

  void stopWaitingForPhone() {
    _isWaitingForPhone = false;
    _hotspotSsid = '';
    notifyListeners();
  }

  Future<bool> connectToDevice(WifiDevice device) async {
    return await _wifiService.connectToDevice(device);
  }

  Future<void> disconnect() async {
    await _wifiService.disconnect();
    if (Platform.isWindows) {
      _connectionStatus = ConnectionStatus.disconnected;
      notifyListeners();
    }
  }

  Future<bool> startServer() async {
    final success = await _wifiService.startServer();
    if (success) {
      if (Platform.isAndroid) {
        _serverIp = _isHotspotMode ? '192.168.43.1' : '192.168.49.1';
      } else {
        await updateWindowsIP();
      }
    }
    return success;
  }

  Future<bool> sendFile(dynamic file, String targetIp, int port) async {
    return await _wifiService.sendFile(file, targetIp, port);
  }

  Future<void> enableHotspot({String? ssid, String? password}) async {
    final result = await _wifiService.startHotspot(ssid: ssid, password: password);
    if (result != null) {
      _isHotspotMode = true;
      _hotspotSsid = result['ssid'] ?? ssid ?? '';
      _hotspotPassword = result['password'] ?? password ?? '';
      _serverIp = '192.168.43.1';
      startServer();
      notifyListeners();
    }
  }

  Future<void> disableHotspot() async {
    _isHotspotMode = false;
    _hotspotSsid = '';
    _hotspotPassword = '';
    _serverIp = '';
    notifyListeners();
  }

  Future<void> toggleReceiveMode() async {
    _isReceiveMode = !_isReceiveMode;
    if (_isReceiveMode) {
      await startServer();
    } else {
      await _wifiService.stopServer();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _wifiService.dispose();
    super.dispose();
  }
}
