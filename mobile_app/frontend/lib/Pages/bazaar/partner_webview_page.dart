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
              onPageStarted: (_) {
                if (mounted) setState(() => _isLoading = true);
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
        backgroundColor: AppColors.darkGreyBackground,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
          ),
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
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              widget.url,
              style: const TextStyle(color: Colors.white38, fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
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
                    color: AppColors.primary,
                    minHeight: 3,
                  ),
                )
                : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
