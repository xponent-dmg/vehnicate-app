// lib/Pages/bazaar/partner_webview_page.dart

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Full-screen WebView that opens a partner's redemption URL.
/// A branded app-bar is shown above the WebView so the user knows which
/// partner they are dealing with.
class PartnerWebviewPage extends StatefulWidget {
  final String partnerName;
  final String url;

  const PartnerWebviewPage({
    super.key,
    required this.partnerName,
    required this.url,
  });

  @override
  State<PartnerWebviewPage> createState() => _PartnerWebviewPageState();
}

class _PartnerWebviewPageState extends State<PartnerWebviewPage> {
  late final WebViewController _controller;
  bool _isLoading = true;
  int _loadProgress = 0;
  late String _host = Uri.parse(widget.url).host;

  @override
  void initState() {
    super.initState();
    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setNavigationDelegate(
            NavigationDelegate(
              onProgress: (progress) {
                if (mounted) setState(() => _loadProgress = progress);
              },
              onPageStarted: (url) {
                if (!mounted) return;
                setState(() {
                  _isLoading = true;
                  _host = Uri.tryParse(url)?.host ?? _host;
                });
              },
              onPageFinished: (_) {
                if (mounted) setState(() => _isLoading = false);
              },
              onNavigationRequest: (_) => NavigationDecision.navigate,
            ),
          )
          ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      appBar: AppBar(
        backgroundColor: AppColors.darkBackground,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.text),
          onPressed: () async {
            if (await _controller.canGoBack()) {
              _controller.goBack();
            } else {
              if (context.mounted) Navigator.of(context).pop();
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.partnerName,
              style: TextStyle(
                color: AppColors.text,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              _host,
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.textMuted),
            onPressed: () => _controller.reload(),
            tooltip: 'Reload',
          ),
          const SizedBox(width: 4),
        ],
        bottom:
            _isLoading
                ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(
                    value: _loadProgress == 0 ? null : _loadProgress / 100,
                    backgroundColor: AppColors.darkBackground,
                    color: AppColors.brandPink,
                    minHeight: 3,
                  ),
                )
                : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
