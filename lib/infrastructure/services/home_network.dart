import 'dart:io';

/// The address of this device on the home network, or null if it is not
/// connected. Never one that can be reached from the internet, and never one
/// of a mobile or VPN connection.
Future<InternetAddress?> findHomeAddress() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  for (final prefix in ['wl', 'eth', 'en']) {
    for (final interface in interfaces) {
      if (!interface.name.startsWith(prefix)) continue;
      for (final address in interface.addresses) {
        if (isPrivateAddress(address)) return address;
      }
    }
  }
  return null;
}

bool isPrivateAddress(InternetAddress address) {
  final [a, b, ...] = address.rawAddress;
  return a == 10 || (a == 172 && b >= 16 && b < 32) || (a == 192 && b == 168);
}
