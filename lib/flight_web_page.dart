import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

// Opens an airline or booking-site page inside the app so the user never leaves Mamash.
class FlightWebPage extends StatefulWidget {
  final String url;
  final String title;
  final bool allowBrowser;
  const FlightWebPage({super.key, required this.url, required this.title, this.allowBrowser = true});

  @override
  State<FlightWebPage> createState() => _FlightWebPageState();
}

class _FlightWebPageState extends State<FlightWebPage> {
  static const Color _bg = Color(0xFF050A0D);
  static const Color _green = Color(0xFF16C784);

  late final WebViewController _c;
  int _progress = 0;
  String _host = '';

  @override
  void initState() {
    super.initState();
    _host = Uri.tryParse(widget.url)?.host ?? '';
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onNavigationRequest: (r) => (r.url.startsWith('https://') || r.url.startsWith('about:'))
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _c.canGoBack()) {
          await _c.goBack();
        } else {
          nav.pop();
        }
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              Row(
                children: [
                  const Icon(Icons.lock, size: 12, color: _green),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(_host,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh), onPressed: () => _c.reload()),
            if (widget.allowBrowser)
            IconButton(
              tooltip: 'Open in browser',
              icon: const Icon(Icons.open_in_browser),
              onPressed: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: const Color(0xFF0A1A1F),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: const Text('Never enter your Mamash PIN or password on this page.',
                  style: TextStyle(color: Colors.white54, fontSize: 12)),
            ),
            if (_progress < 100) LinearProgressIndicator(value: _progress / 100, color: _green, minHeight: 2),
            Expanded(child: WebViewWidget(controller: _c)),
          ],
        ),
      ),
    );
  }
}
