// The DNS fallback that keeps the phone build reachable on carriers that block
// the Supabase hostname. It needs sockets, so it only exists on io platforms;
// the web build uses the browser's own networking.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

// Some carriers and private-DNS setups block the Supabase hostname for apps
// while browsers still reach it, because browsers use their own DNS-over-HTTPS.
// Every request to the Supabase host goes through a loopback CONNECT proxy that
// chooses the target address itself: DoH first, then the host's known Cloudflare
// addresses, then the device resolver as a last resort. TLS/SNI and the Host
// header stay on the real hostname in every case, and resolverStatus records
// which path the last connection actually used.
const _supabaseFallbackIps = <String>['104.18.38.10', '172.64.149.246'];

void Function(String)? _statusSink;
void _status(String v)=>_statusSink?.call(v);

Future<http.Client?> dohFallbackClient(String host, void Function(String) onStatus) async {
  _statusSink=onStatus;
  String? dohIp;
  try {
    dohIp = await resolveOverDoh(host).timeout(const Duration(seconds: 3), onTimeout: () => null);
  } catch (_) {
    dohIp = null;
  }
  final candidates = <List<String>>[
    if (dohIp != null) ['DoH', dohIp],
    for (final ip in _supabaseFallbackIps) ['static', ip],
  ];
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((client) => tunnelConnect(client, host, candidates));
  final inner = HttpClient()
    ..connectionTimeout = const Duration(seconds: 30)
    ..idleTimeout = const Duration(seconds: 30)
    ..findProxy = ((Uri uri) => 'PROXY 127.0.0.1:${server.port}');
  _status(dohIp != null ? 'DoH $dohIp' : 'static ${_supabaseFallbackIps.first}');
  return IOClient(inner);
}

Future<String?> resolveOverDoh(String host) async {
  const endpoints = <String>['cloudflare-dns.com', 'dns.google'];
  for (final endpoint in endpoints) {
    {
      try {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
        final request = await client
            .getUrl(Uri.https(endpoint, '/dns-query', {'name': host, 'type': 'A'}))
            .timeout(const Duration(seconds: 3));
        request.headers.set(HttpHeaders.acceptHeader, 'application/dns-json');
        final response = await request.close().timeout(const Duration(seconds: 3));
        final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
        client.close(force: true);
        final decoded = jsonDecode(body);
        final answers = decoded is Map ? decoded['Answer'] : null;
        if (answers is List) {
          for (final answer in answers) {
            if (answer is Map && answer['type'] == 1 && answer['data'] is String) {
              return (answer['data'] as String).trim();
            }
          }
        }
      } catch (_) {}
    }
  }
  return null;
}

// Minimal CONNECT proxy on loopback: only the Supabase host is redirected, and
// its address is chosen from the resolver candidates before falling back to the
// device resolver by name. Everything else is connected by name as usual.
void tunnelConnect(Socket client, String host, List<List<String>> candidates) {
  final pending = <int>[];
  Socket? upstream;
  var connecting = false;
  client.listen((chunk) {
    if (upstream != null) {
      upstream!.add(chunk);
      return;
    }
    pending.addAll(chunk);
    if (connecting) return;
    final end = _headerEnd(pending);
    if (end == null) {
      if (pending.length > 16384) client.destroy();
      return;
    }
    connecting = true;
    final head = String.fromCharCodes(pending.sublist(0, end[0]));
    final rest = pending.sublist(end[1]);
    final parts = head.split('\r\n').first.split(' ');
    if (parts.length < 2 || parts.first.toUpperCase() != 'CONNECT') {
      client.write('HTTP/1.1 405 Method Not Allowed\r\n\r\n');
      client.flush().whenComplete(client.destroy);
      return;
    }
    final authority = parts[1];
    final targetHost = authority.contains(':') ? authority.substring(0, authority.lastIndexOf(':')) : authority;
    final port = int.tryParse(authority.contains(':') ? authority.substring(authority.lastIndexOf(':') + 1) : '443') ?? 443;
    openUpstream(targetHost, port, targetHost == host ? candidates : const []).then((socket) {
      if (socket == null) {
        client.destroy();
        return;
      }
      upstream = socket;
      client.write('HTTP/1.1 200 Connection Established\r\n\r\n');
      client.flush().then((_) {
        if (rest.isNotEmpty) socket.add(rest);
      });
      socket.listen(client.add, onDone: client.destroy, onError: (_) => client.destroy(), cancelOnError: true);
    });
  }, onError: (_) => client.destroy(), cancelOnError: true);
}

Future<Socket?> openUpstream(String targetHost, int port, List<List<String>> candidates) async {
  for (final candidate in candidates) {
    try {
      final socket = await Socket.connect(candidate[1], port, timeout: const Duration(seconds: 3));
      _status('${candidate[0]} ${candidate[1]}');
      return socket;
    } catch (_) {}
  }
  try {
    final socket = await Socket.connect(targetHost, port, timeout: const Duration(seconds: 4));
    _status('system DNS');
    return socket;
  } catch (_) {
    _status('no route to $targetHost');
    return null;
  }
}

List<int>? _headerEnd(List<int> bytes) {
  for (var i = 3; i < bytes.length; i++) {
    if (bytes[i - 3] == 13 && bytes[i - 2] == 10 && bytes[i - 1] == 13 && bytes[i] == 10) return [i - 3, i + 1];
  }
  return null;
}
