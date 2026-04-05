import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/app_provider.dart';
import '../models/device_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppProvider>().initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('YegnShare'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.wifi_tethering),
            onPressed: () => _showHotspotDialog(context),
            tooltip: 'Enable Hotspot',
          ),
        ],
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, child) {
          return Column(
            children: [
              _buildConnectionStatus(provider),
              const Divider(),
              Expanded(
                child: provider.isHotspotMode
                    ? _buildHotspotView(provider)
                    : _buildDeviceList(provider),
              ),
              if (provider.currentTransfer != null)
                _buildTransferProgress(provider),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _pickAndSendFile(context),
        icon: const Icon(Icons.send),
        label: const Text('Send File'),
      ),
    );
  }

  Widget _buildConnectionStatus(AppProvider provider) {
    Color statusColor;
    String statusText;
    IconData statusIcon;

    switch (provider.connectionStatus) {
      case ConnectionStatus.disconnected:
        statusColor = Colors.grey;
        statusText = 'Not connected';
        statusIcon = Icons.wifi_off;
        break;
      case ConnectionStatus.discovering:
        statusColor = Colors.blue;
        statusText = 'Scanning for devices...';
        statusIcon = Icons.search;
        break;
      case ConnectionStatus.connecting:
        statusColor = Colors.orange;
        statusText = 'Connecting...';
        statusIcon = Icons.sync;
        break;
      case ConnectionStatus.connected:
        statusColor = Colors.green;
        statusText = 'Connected to ${provider.serverIp}';
        statusIcon = Icons.wifi;
        break;
      case ConnectionStatus.error:
        statusColor = Colors.red;
        statusText = 'Connection error';
        statusIcon = Icons.error;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      color: statusColor.withAlpha(30),
      child: Row(
        children: [
          Icon(statusIcon, color: statusColor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              provider.isHotspotMode
                  ? 'Hotspot: ${provider.hotspotSsid} (${provider.serverIp})'
                  : statusText,
              style: TextStyle(color: statusColor, fontWeight: FontWeight.w500),
            ),
          ),
          if (provider.connectionStatus != ConnectionStatus.disconnected &&
              !provider.isHotspotMode)
            IconButton(
              icon: const Icon(Icons.stop),
              onPressed: () => provider.disconnect(),
            ),
        ],
      ),
    );
  }

  Widget _buildDeviceList(AppProvider provider) {
    if (provider.devices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.devices_other, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('No devices found'),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => provider.startDiscovery(),
              icon: const Icon(Icons.refresh),
              label: const Text('Scan'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: provider.devices.length,
      itemBuilder: (context, index) {
        final device = provider.devices[index];
        return ListTile(
          leading: const Icon(Icons.laptop),
          title: Text(device.name),
          subtitle: Text(device.isGroupOwner ? 'Group Owner' : 'Peer'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => provider.connectToDevice(device),
        );
      },
    );
  }

  Widget _buildHotspotView(AppProvider provider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.wifi_tethering, size: 64, color: Colors.green),
          const SizedBox(height: 16),
          const Text('Hotspot Mode Active', style: TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text(
            'SSID: ${provider.hotspotSsid}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Text('Password: ${provider.hotspotPassword}'),
          Text(
            'IP: ${provider.serverIp}',
            style: const TextStyle(color: Colors.blue),
          ),
          const SizedBox(height: 16),
          const Text('Share this info with your Windows PC'),
        ],
      ),
    );
  }

  Widget _buildTransferProgress(AppProvider provider) {
    final transfer = provider.currentTransfer!;
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.blue.withAlpha(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Transfer: ${transfer.fileName}'),
          if (transfer.status == TransferStatus.transferring)
            LinearProgressIndicator(value: transfer.progress),
          Text(_getStatusText(transfer.status)),
        ],
      ),
    );
  }

  String _getStatusText(TransferStatus status) {
    switch (status) {
      case TransferStatus.idle:
        return 'Ready';
      case TransferStatus.transferring:
        return 'Transferring...';
      case TransferStatus.completed:
        return 'Completed!';
      case TransferStatus.failed:
        return 'Failed!';
    }
  }

  void _showHotspotDialog(BuildContext context) {
    final ssidController = TextEditingController(text: 'YegnShare');
    final passwordController = TextEditingController(text: '12345678');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Enable Hotspot'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ssidController,
              decoration: const InputDecoration(labelText: 'SSID'),
            ),
            TextField(
              controller: passwordController,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              context.read<AppProvider>().enableHotspot(
                ssidController.text,
                passwordController.text,
              );
              Navigator.pop(context);
            },
            child: const Text('Enable'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndSendFile(BuildContext context) async {
    final provider = context.read<AppProvider>();

    if (!provider.isHotspotMode &&
        provider.connectionStatus != ConnectionStatus.connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please connect to a device first')),
      );
      return;
    }

    final result = await FilePicker.platform.pickFiles();
    if (result != null && result.files.isNotEmpty) {
      final file = File(result.files.first.path!);
      final targetIp = provider.isHotspotMode
          ? provider.serverIp
          : provider.serverIp;
      await provider.sendFile(file, targetIp, 8888);
    }
  }
}
