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
    if (!Platform.isAndroid) return true;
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
        final ownerIp = call.arguments['ownerIp'];
        final isGroupOwner = call.arguments['isGroupOwner'] ?? false;
        
        if (status == ConnectionStatus.connected && ownerIp != null) {
          _isServer = isGroupOwner;
          if (_isServer) {
            startServer();
          }
          _connectionController.add(status);
          // Special event to notify about IP
          _channel.invokeMethod('log', 'Connected. Owner IP: $ownerIp, Am I owner: $_isServer');
        } else {
          _connectionController.add(status);
        }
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

  Future<Map<String, dynamic>?> startHotspot({String? ssid, String? password}) async {
    try {
      final result = await _channel.invokeMethod('startHotspot', {
        'ssid': ssid,
        'password': password,
      });
      return Map<String, dynamic>.from(result);
    } catch (e) {
      return null;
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
    String? fileName;
    int? totalBytes;
    int receivedBytes = 0;
    IOSink? fileSink;
    bool headerProcessed = false;
    List<int> headerBuffer = [];

    client.listen(
      (data) async {
        if (!headerProcessed) {
          headerBuffer.addAll(data);
          if (headerBuffer.length >= 8) {
            final byteData = ByteData.sublistView(Uint8List.fromList(headerBuffer));
            final totalLen = byteData.getUint32(0, Endian.big);
            final nameLen = byteData.getUint32(4, Endian.big);
            
            if (headerBuffer.length >= 8 + nameLen) {
              fileName = String.fromCharCodes(headerBuffer.sublist(8, 8 + nameLen));
              totalBytes = totalLen - nameLen;
              headerProcessed = true;
              
              final downloadsDir = Directory('/storage/emulated/0/Download');
              final file = File('${downloadsDir.path}/$fileName');
              fileSink = file.openWrite();
              
              final remainingData = headerBuffer.sublist(8 + nameLen);
              if (remainingData.isNotEmpty) {
                fileSink!.add(remainingData);
                receivedBytes += remainingData.length;
                _transferController.add(TransferProgress(
                  fileName: fileName!,
                  totalBytes: totalBytes!,
                  transferredBytes: receivedBytes,
                  status: TransferStatus.transferring,
                ));
              }
            }
          }
        } else {
          fileSink!.add(data);
          receivedBytes += data.length;
          _transferController.add(TransferProgress(
            fileName: fileName!,
            totalBytes: totalBytes!,
            transferredBytes: receivedBytes,
            status: TransferStatus.transferring,
          ));
        }
      },
      onDone: () async {
        await fileSink?.flush();
        await fileSink?.close();
        if (fileName != null && totalBytes != null) {
          _transferController.add(TransferProgress(
            fileName: fileName!,
            totalBytes: totalBytes!,
            transferredBytes: totalBytes!,
            status: TransferStatus.completed,
          ));
        }
      },
      onError: (e) {
        fileSink?.close();
        _transferController.add(TransferProgress(
          fileName: fileName ?? 'Unknown',
          totalBytes: totalBytes ?? 0,
          transferredBytes: receivedBytes,
          status: TransferStatus.failed,
        ));
      },
    );
  }

  Future<bool> sendFile(File file, String targetIp, int port) async {
    try {
      final fileName = file.path.split('/').last;
      final fileLength = await file.length();
      
      _transferController.add(TransferProgress(
        fileName: fileName,
        totalBytes: fileLength,
        transferredBytes: 0,
        status: TransferStatus.transferring,
      ));

      final socket = await Socket.connect(targetIp, port);
      
      // Header: [Total Length (4) | FileName Length (4) | FileName (N)]
      final nameBytes = fileName.codeUnits;
      final header = ByteData(8 + nameBytes.length);
      header.setUint32(0, nameBytes.length + fileLength, Endian.big);
      header.setUint32(4, nameBytes.length, Endian.big);
      for (int i = 0; i < nameBytes.length; i++) {
        header.setUint8(8 + i, nameBytes[i]);
      }
      
      socket.add(header.buffer.asUint8List());
      
      final stream = file.openRead();
      int sentBytes = 0;
      
      await for (final chunk in stream) {
        socket.add(chunk);
        sentBytes += chunk.length;
        _transferController.add(TransferProgress(
          fileName: fileName,
          totalBytes: fileLength,
          transferredBytes: sentBytes,
          status: TransferStatus.transferring,
        ));
      }
      
      await socket.flush();
      await socket.close();
      
      _transferController.add(TransferProgress(
        fileName: fileName,
        totalBytes: fileLength,
        transferredBytes: fileLength,
        status: TransferStatus.completed,
      ));
      return true;
    } catch (e) {
      _transferController.add(TransferProgress(
        fileName: file.path.split('/').last,
        totalBytes: 0,
        transferredBytes: 0,
        status: TransferStatus.failed,
      ));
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
