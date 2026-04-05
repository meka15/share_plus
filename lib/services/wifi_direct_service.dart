import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import '../models/device_model.dart';

class WifiDirectService {
  static const MethodChannel _channel = MethodChannel(
    'com.yegnshare.wifi_direct',
  );

  static final WifiDirectService _instance = WifiDirectService._internal();
  factory WifiDirectService() => _instance;
  WifiDirectService._internal();

  final StreamController<List<WifiDevice>> _devicesController =
      StreamController<List<WifiDevice>>.broadcast();
  final StreamController<ConnectionStatus> _connectionController =
      StreamController<ConnectionStatus>.broadcast();
  final StreamController<TransferProgress> _transferController =
      StreamController<TransferProgress>.broadcast();

  Stream<List<WifiDevice>> get devicesStream => _devicesController.stream;
  Stream<ConnectionStatus> get connectionStream => _connectionController.stream;
  Stream<TransferProgress> get transferStream => _transferController.stream;

  ServerSocket? _serverSocket;
  Socket? _clientSocket;
  List<WifiDevice> _discoveredDevices = [];
  WifiDevice? _connectedDevice;
  bool _isServer = false;
  int _serverPort = 8888;

  Future<bool> initialize() async {
    try {
      await _channel.invokeMethod('initialize');
      _channel.setMethodCallHandler(_handleMethodCall);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onDevicesFound':
        final List<dynamic> devices = call.arguments ?? [];
        _discoveredDevices = devices.map((d) => WifiDevice.fromMap(d)).toList();
        _devicesController.add(_discoveredDevices);
        break;
      case 'onConnectionChanged':
        final status = ConnectionStatus.values[call.arguments['status'] ?? 0];
        _connectionController.add(status);
        break;
    }
  }

  Future<void> startDiscovery() async {
    _connectionController.add(ConnectionStatus.discovering);
    try {
      await _channel.invokeMethod('startDiscovery');
    } catch (e) {
      _connectionController.add(ConnectionStatus.error);
    }
  }

  Future<void> stopDiscovery() async {
    try {
      await _channel.invokeMethod('stopDiscovery');
    } catch (e) {}
  }

  Future<bool> connectToDevice(WifiDevice device) async {
    _connectionController.add(ConnectionStatus.connecting);
    try {
      final result = await _channel.invokeMethod('connectToDevice', {
        'macAddress': device.macAddress,
        'isGroupOwner': device.isGroupOwner,
      });
      if (result == true) {
        _connectedDevice = device;
        _connectionController.add(ConnectionStatus.connected);
        return true;
      }
      _connectionController.add(ConnectionStatus.error);
      return false;
    } catch (e) {
      _connectionController.add(ConnectionStatus.error);
      return false;
    }
  }

  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod('disconnect');
    } catch (e) {}
    _connectedDevice = null;
    _connectionController.add(ConnectionStatus.disconnected);
  }

  Future<bool> startServer() async {
    try {
      _serverSocket = await ServerSocket.bind(
        InternetAddress.anyIPv4,
        _serverPort,
      );
      _isServer = true;
      _acceptConnections();
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> _acceptConnections() async {
    if (_serverSocket == null) return;
    await for (final client in _serverSocket!) {
      _clientSocket = client;
      _handleClientConnection(client);
    }
  }

  List<int> _receivedData = [];

  Future<void> _handleClientConnection(Socket client) async {
    _receivedData = [];
    client.listen(
      (data) {
        _receivedData.addAll(data);
      },
      onDone: () {
        _processReceivedData(Uint8List.fromList(_receivedData));
      },
      onError: (e) {
        _transferController.add(
          TransferProgress(
            fileName: '',
            totalBytes: 0,
            transferredBytes: 0,
            status: TransferStatus.failed,
          ),
        );
      },
    );
  }

  Future<void> _processReceivedData(Uint8List data) async {
    if (data.length < 8) return;
    final byteData = ByteData.sublistView(data);
    final fileNameLength = byteData.getUint32(4, Endian.big);
    final fileName = String.fromCharCodes(data.sublist(8, 8 + fileNameLength));
    final fileData = data.sublist(8 + fileNameLength);
    final downloadsDir = Directory('/storage/emulated/0/Download');
    final file = File('${downloadsDir.path}/$fileName');
    await file.writeAsBytes(fileData);
    _transferController.add(
      TransferProgress(
        fileName: fileName,
        totalBytes: fileData.length,
        transferredBytes: fileData.length,
        status: TransferStatus.completed,
      ),
    );
  }

  Future<bool> sendFile(File file, String targetIp, int port) async {
    try {
      _transferController.add(
        TransferProgress(
          fileName: file.path.split('/').last,
          totalBytes: file.lengthSync(),
          transferredBytes: 0,
          status: TransferStatus.transferring,
        ),
      );
      final socket = await Socket.connect(targetIp, port);
      final fileName = file.path.split('/').last;
      final fileData = await file.readAsBytes();
      final byteData = ByteData(4 + 4 + fileName.length + fileData.length);
      byteData.setUint32(0, fileName.length + fileData.length, Endian.big);
      byteData.setUint32(4, fileName.length, Endian.big);
      int offset = 8;
      for (int i = 0; i < fileName.length; i++) {
        byteData.setUint8(offset++, fileName.codeUnitAt(i));
      }
      for (int i = 0; i < fileData.length; i++) {
        byteData.setUint8(offset++, fileData[i]);
      }
      socket.add(byteData.buffer.asUint8List());
      await socket.flush();
      await socket.close();
      _transferController.add(
        TransferProgress(
          fileName: fileName,
          totalBytes: fileData.length,
          transferredBytes: fileData.length,
          status: TransferStatus.completed,
        ),
      );
      return true;
    } catch (e) {
      _transferController.add(
        TransferProgress(
          fileName: file.path.split('/').last,
          totalBytes: 0,
          transferredBytes: 0,
          status: TransferStatus.failed,
        ),
      );
      return false;
    }
  }

  Future<void> stopServer() async {
    await _serverSocket?.close();
    _serverSocket = null;
    _isServer = false;
  }

  void dispose() {
    stopDiscovery();
    stopServer();
    _devicesController.close();
    _connectionController.close();
    _transferController.close();
  }
}
