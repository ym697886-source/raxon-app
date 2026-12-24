// The web build has no sockets to work with; the browser resolves the host and
// supplies its own client, so this is a no-op.
import 'package:http/http.dart' as http;

Future<http.Client?> dohFallbackClient(String host, void Function(String) onStatus) async => null;
