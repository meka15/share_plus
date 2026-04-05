import 'dart:io';
import 'dart:convert';

class WindowsWifiService {
  Future<List<String>> scanHotspots() async {
    if (!Platform.isWindows) return [];
    
    try {
      final result = await Process.run('netsh', ['wlan', 'show', 'networks']);
      final output = result.stdout.toString();
      final List<String> ssids = [];
      
      final lines = output.split('\n');
      for (final line in lines) {
        if (line.contains('SSID')) {
          final parts = line.split(':');
          if (parts.length > 1) {
            ssids.add(parts[1].trim());
          }
        }
      }
      return ssids;
    } catch (e) {
      return [];
    }
  }

  Future<bool> connectToHotspot(String ssid, String password) async {
    if (!Platform.isWindows) return false;
    
    try {
      // Create XML profile for netsh
      final profile = '''
<?xml version="1.0"?>
<WLANProfile xmlns="http://www.microsoft.com/networking/WLAN/profile/v1">
	<name>$ssid</name>
	<SSIDConfig>
		<SSID>
			<name>$ssid</name>
		</SSID>
	</SSIDConfig>
	<connectionType>ESS</connectionType>
	<connectionMode>manual</connectionMode>
	<MSM>
		<security>
			<authEncryption>
				<authentication>WPA2PSK</authentication>
				<encryption>AES</encryption>
				<useOneX>false</useOneX>
			</authEncryption>
			<sharedKey>
				<keyType>passphrase</keyType>
				<protected>false</protected>
				<keyMaterial>$password</keyMaterial>
			</sharedKey>
		</security>
	</MSM>
</WLANProfile>
      ''';
      
      final file = File('temp_wifi_profile.xml');
      await file.writeAsString(profile);
      
      await Process.run('netsh', ['wlan', 'add', 'profile', 'filename=temp_wifi_profile.xml']);
      final connectResult = await Process.run('netsh', ['wlan', 'connect', 'name=$ssid']);
      
      await file.delete();
      return connectResult.exitCode == 0;
    } catch (e) {
      return false;
    }
  }

  Future<String?> getLocalIP() async {
    try {
      final interfaces = await NetworkInterface.list();
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
