import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../providers/app_provider.dart';
import '../models/device_model.dart';
import '../widgets/transfer_card.dart';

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
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(context),
          SliverToBoxAdapter(
            child: Consumer<AppProvider>(
              builder: (context, provider, child) {
                return _buildConnectionStatusBanner(provider);
              },
            ),
          ),
          Consumer<AppProvider>(
            builder: (context, provider, child) {
              if (provider.currentTransfer != null) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: TransferCard(progress: provider.currentTransfer!),
                  ),
                );
              }
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            },
          ),
          Consumer<AppProvider>(
            builder: (context, provider, child) {
              return SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: provider.isHotspotMode
                    ? SliverToBoxAdapter(child: _buildHotspotView(provider))
                    : _buildMainContent(provider),
              );
            },
          ),
        ],
      ),
      floatingActionButton: Consumer<AppProvider>(
        builder: (context, provider, child) {
          bool isConnected = provider.connectionStatus == ConnectionStatus.connected || provider.isHotspotMode;
          return FloatingActionButton.extended(
            onPressed: isConnected ? () => _pickAndSendFile(context) : null,
            backgroundColor: isConnected ? Colors.deepPurple : Colors.grey,
            icon: const Icon(Icons.send, color: Colors.white),
            label: const Text('Send File', style: TextStyle(color: Colors.white)),
          );
        },
      ),
    );
  }

  Widget _buildSliverAppBar(BuildContext context) {
    return SliverAppBar.large(
      title: const Text(
        'YegnShare',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 26),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.qr_code_scanner),
          onPressed: () => _showScanner(context),
          tooltip: 'Scan QR',
        ),
        IconButton(
          icon: const Icon(Icons.wifi_tethering),
          onPressed: () => _showHotspotDialog(context),
          tooltip: 'Host Hotspot',
        ),
        const SizedBox(width: 8),
      ],
      backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      expandedHeight: 180,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
    );
  }

  Widget _buildConnectionStatusBanner(AppProvider provider) {
    Color statusColor;
    String statusText;
    IconData statusIcon;

    switch (provider.connectionStatus) {
      case ConnectionStatus.disconnected:
        statusColor = Colors.grey[700]!;
        statusText = 'Not Connected';
        statusIcon = Icons.wifi_off_rounded;
        break;
      case ConnectionStatus.discovering:
        statusColor = Colors.blue;
        statusText = 'Scanning for devices...';
        statusIcon = Icons.search_rounded;
        break;
      case ConnectionStatus.connecting:
        statusColor = Colors.orange;
        statusText = 'Connecting...';
        statusIcon = Icons.sync_rounded;
        break;
      case ConnectionStatus.connected:
        statusColor = Colors.green;
        statusText = 'Connected to ${provider.serverIp}';
        statusIcon = Icons.wifi_rounded;
        break;
      case ConnectionStatus.error:
        statusColor = Colors.red;
        statusText = 'Connection Error';
        statusIcon = Icons.error_outline_rounded;
        break;
    }

    if (provider.isHotspotMode) {
      statusColor = Colors.green;
      statusText = 'Hotspot Active: ${provider.hotspotSsid}';
      statusIcon = Icons.wifi_tethering_rounded;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: statusColor.withAlpha(20),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withAlpha(50)),
      ),
      child: Row(
        children: [
          Icon(statusIcon, color: statusColor, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              statusText,
              style: TextStyle(
                color: statusColor,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          if (provider.connectionStatus != ConnectionStatus.disconnected || provider.isHotspotMode)
            GestureDetector(
              onTap: () => provider.isHotspotMode ? provider.disableHotspot() : provider.disconnect(),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: statusColor.withAlpha(40),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.close, color: statusColor, size: 14),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMainContent(AppProvider provider) {
    if (provider.isWindows) {
      if (provider.hotspotSsid.isNotEmpty) {
        return SliverToBoxAdapter(child: _buildHotspotView(provider));
      }

      if (provider.scanResults.isEmpty) {
        return SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.wifi_find_rounded, size: 80, color: Colors.blue),
                const SizedBox(height: 16),
                const Text('No Wi-Fi networks found'),
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => provider.startDiscovery(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Scan'),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton.icon(
                      onPressed: () => provider.generatePCConfig(),
                      icon: const Icon(Icons.qr_code_rounded),
                      label: const Text('Host Share'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }

      return SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final ssid = provider.scanResults[index];
            bool isConnecting = provider.connectionStatus == ConnectionStatus.connecting;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.wifi_lock_rounded, color: Colors.blue),
                title: Text(ssid, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Wi-Fi Network'),
                trailing: isConnecting ? const CircularProgressIndicator() : const Icon(Icons.login_rounded),
                onTap: isConnecting ? null : () => _promptForPassword(context, ssid),
              ),
            );
          },
          childCount: provider.scanResults.length,
        ),
      );
    }

    if (provider.devices.isEmpty && provider.connectionStatus != ConnectionStatus.discovering) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withAlpha(15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.devices_other, size: 80, color: Colors.deepPurple),
              ),
              const SizedBox(height: 24),
              const Text(
                'Ready to Share',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Start scanning to find nearby devices\nor host a hotspot for offline sharing',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: () => provider.startDiscovery(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Search Devices'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final device = provider.devices[index];
          bool isConnecting = provider.connectionStatus == ConnectionStatus.connecting;
          
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  device.name.toLowerCase().contains('pc') || device.name.toLowerCase().contains('windows')
                      ? Icons.laptop_windows_rounded
                      : Icons.smartphone_rounded,
                  color: Colors.deepPurple,
                ),
              ),
              title: Text(
                device.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(device.macAddress, style: const TextStyle(fontSize: 12)),
              trailing: isConnecting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.chevron_right_rounded),
              onTap: isConnecting ? null : () => provider.connectToDevice(device),
            ),
          );
        },
        childCount: provider.devices.length,
      ),
    );
  }

  Widget _buildHotspotView(AppProvider provider) {
    final qrData = 'WIFI:S:${provider.hotspotSsid};T:WPA;P:${provider.hotspotPassword};;';
    return Center(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(20),
              blurRadius: 20,
              offset: const Offset(0, 10),
            )
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_tethering, size: 64, color: Colors.green),
            const SizedBox(height: 16),
            const Text(
              'Hotspot Active',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 200.0,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            _buildHotspotInfoRow('SSID', provider.hotspotSsid),
            _buildHotspotInfoRow('Password', provider.hotspotPassword),
            _buildHotspotInfoRow('Server IP', provider.serverIp),
            const SizedBox(height: 24),
            const Text(
              'Scan this QR with the other device\nto connect automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHotspotInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  void _showHotspotDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start Mobile Hotspot'),
        content: const Text(
          'This will enable a local-only hotspot. Other devices can connect to this network and share files.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              context.read<AppProvider>().enableHotspot(ssid: 'YegnShare', password: '');
              Navigator.pop(context);
            },
            child: const Text('Start Hotspot'),
          ),
        ],
      ),
    );
  }

  Future<void> _showScanner(BuildContext context) async {
    var status = await Permission.camera.status;
    print('Camera status: $status');
    
    if (status.isPermanentlyDenied) {
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Permission Required'),
            content: const Text('Camera access is permanently denied. Please enable it in app settings.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => openAppSettings(), child: const Text('App Settings')),
            ],
          ),
        );
      }
      return;
    }

    if (!status.isGranted) {
      status = await Permission.camera.request();
    }

    if (!status.isGranted) return;
    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 16),
            const Text(
              'Scan Connection QR',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: MobileScanner(
                  onDetect: (capture) {
                    final List<Barcode> barcodes = capture.barcodes;
                    for (final barcode in barcodes) {
                      final String? code = barcode.rawValue;
                      print('Scanned QR: $code');
                      if (code != null && code.startsWith('WIFI:')) {
                        // WIFI:S:ssid;T:WPA;P:pass;;
                        final ssidMatch = RegExp(r'S:([^;]+);').firstMatch(code);
                        final passMatch = RegExp(r'P:([^;]+);').firstMatch(code);
                        
                        if (ssidMatch != null && passMatch != null) {
                          final ssid = ssidMatch.group(1)!;
                          final pass = passMatch.group(1)!;
                          
                          Navigator.pop(context);
                          context.read<AppProvider>().enableHotspot(ssid: ssid, password: pass);
                          return;
                        }
                      }
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendFile(BuildContext context) async {
    final provider = context.read<AppProvider>();
    final result = await FilePicker.platform.pickFiles();
    
    if (result != null && result.files.isNotEmpty) {
      final file = File(result.files.first.path!);
      // Use the detected serverIp if not host, otherwise wait for connection
      await provider.sendFile(file, provider.serverIp, 8888);
    }
  }

  void _promptForPassword(BuildContext context, String ssid) {
    final passwordController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Connect to $ssid'),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              context.read<AppProvider>().connectToWindowsHotspot(ssid, passwordController.text);
              Navigator.pop(context);
            },
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }
}
