import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/practice_bazaar_service.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// One coupon, to show at the partner's counter. While it's open it notices
/// when staff mark the coupon used, and tears the ticket.
class CouponPage extends StatefulWidget {
  const CouponPage({
    super.key,
    required this.coupon,
    required this.partner,
    required this.service,
    this.isNew = false,
  });
  final BazaarCoupon coupon;
  final BazaarPartner partner;
  final BazaarService service;

  /// Just bought, so the ticket pops in.
  final bool isNew;

  @override
  State<CouponPage> createState() => _CouponPageState();
}

class _CouponPageState extends State<CouponPage> with TickerProviderStateMixin {
  late BazaarCoupon _coupon = widget.coupon;

  /// First 60% tears the ticket, the rest lands the stamp.
  late final _redeem = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
    value: _coupon.isUsed ? 1 : 0,
  );
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
    value: widget.isNew ? 0 : 1,
  );
  Timer? _poll;
  bool _checking = false;
  bool _ripFelt = false;
  bool _stampFelt = false;

  static const _tearEnd = 0.6;
  static const _stampStart = 0.7;
  static const _stampEnd = 0.86;

  @override
  void initState() {
    super.initState();
    _redeem.addListener(_vibrate);
    if (widget.isNew) _entrance.forward();
    if (_coupon.isReady && !_coupon.practice) {
      _poll = Timer.periodic(const Duration(seconds: 4), (_) => _check());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _redeem.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void _vibrate() {
    if (!_redeem.isAnimating) return;
    if (!_ripFelt) {
      _ripFelt = true;
      HapticFeedback.mediumImpact();
    }
    if (!_stampFelt && _redeem.value >= _stampEnd) {
      _stampFelt = true;
      HapticFeedback.heavyImpact();
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      final now = await widget.service.fetchCoupon(_coupon.code);
      if (mounted && now != null && now.isUsed) _showRedeemed(now);
    } catch (_) {
      // Offline for a moment: the next check tries again.
    } finally {
      _checking = false;
    }
  }

  void _showRedeemed(BazaarCoupon used) {
    if (_coupon.isUsed) return;
    _poll?.cancel();
    setState(() => _coupon = used);
    if (MediaQuery.disableAnimationsOf(context)) {
      _redeem.value = 1;
    } else {
      _redeem.forward(from: 0);
    }
  }

  void _pretendStaff(String usedFor) => _showRedeemed(
    (widget.service as PracticeBazaarService).redeem(_coupon, usedFor),
  );

  @override
  Widget build(BuildContext context) {
    final partner = widget.partner;
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
                  ),
                  const Spacer(),
                  if (_coupon.practice) const PracticeTag(),
                  const SizedBox(width: 8),
                ],
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: AnimatedBuilder(
                  animation: Listenable.merge([_redeem, _entrance]),
                  builder: (context, _) {
                    final t = _entrance.value;
                    return Opacity(
                      opacity: (t * 2).clamp(0, 1),
                      child: Transform.scale(
                        scale: 0.8 + 0.2 * Curves.easeOutBack.transform(t),
                        child: _ticket(),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 22),
              if (_coupon.isReady) ...[
                Text(
                  'Show this code at ${partner.name}. It works once, for one '
                  'of the two services.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, height: 1.5),
                ),
                const SizedBox(height: 8),
                if (_coupon.practice)
                  _PretendStaff(onUse: _pretendStaff)
                else
                  TextButton(
                    onPressed:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder:
                                (_) => PartnerWebviewPage(
                                  partnerName: partner.name,
                                  url: partner.url,
                                ),
                          ),
                        ),
                    child: Text(
                      'Open ${partner.name} website',
                      style: TextStyle(color: AppColors.textBody),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _ticket() {
    final date = DateFormat('d MMM yyyy');
    final faint = Colors.white.withValues(alpha: 0.85);
    final used = _coupon.isUsed;
    final v = _redeem.value;
    final stamp = ((v - _stampStart) / (_stampEnd - _stampStart)).clamp(
      0.0,
      1.0,
    );
    return CouponTicket(
      faded: _coupon.isExpired,
      tear: (v / _tearEnd).clamp(0, 1),
      top: Padding(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 18),
        child: Column(
          children: [
            PartnerMark(widget.partner.name, size: 68),
            const SizedBox(height: 16),
            Text(
              widget.partner.name,
              style: BrandText.display(size: 24, color: Colors.white),
            ),
            const SizedBox(height: 12),
            Text(
              switch (_coupon.usedFor) {
                'inspection' =>
                  '${shortNumber(_coupon.inspectionPct)}% off\nyour vehicle inspection',
                'service' =>
                  '${shortNumber(_coupon.servicePct)}% off\nyour general service',
                _ =>
                  '${shortNumber(_coupon.inspectionPct)}% off a vehicle '
                      'inspection\nor ${shortNumber(_coupon.servicePct)}% '
                      'off a general service',
              },
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
        child: Column(
          children: [
            Text('Coupon code', style: TextStyle(color: faint)),
            const SizedBox(height: 10),
            FittedBox(
              child: Text(
                _coupon.displayCode,
                style: BrandText.mono(
                  size: 30,
                  color: Colors.white.withValues(alpha: used ? 0.7 : 1),
                  weight: FontWeight.w700,
                  spacing: 2,
                ).copyWith(
                  decoration: used ? TextDecoration.lineThrough : null,
                  decorationColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 22),
            if (used)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child:
                    stamp == 0
                        // Same space, so nothing jumps when it lands.
                        ? Opacity(
                          opacity: 0,
                          child: RedeemedStamp(
                            progress: 1,
                            date: date.format(_coupon.usedAt!),
                          ),
                        )
                        : RedeemedStamp(
                          progress: stamp,
                          date: date.format(_coupon.usedAt!),
                        ),
              )
            else ...[
              TicketButton(
                onPressed:
                    _coupon.isReady
                        ? () {
                          Clipboard.setData(
                            ClipboardData(text: _coupon.displayCode),
                          );
                          CustomSnackBar.showSuccess(context, 'Code copied');
                        }
                        : null,
                child: Text(_coupon.isExpired ? 'Expired' : 'Copy code'),
              ),
              const SizedBox(height: 16),
              Text(
                '${_coupon.isExpired ? 'Expired on' : 'Valid till'} '
                '${date.format(_coupon.expiresAt)}',
                style: TextStyle(color: faint, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Practice only: does what staff do on their own page.
class _PretendStaff extends StatelessWidget {
  const _PretendStaff({required this.onUse});
  final void Function(String usedFor) onUse;

  @override
  Widget build(BuildContext context) => GlassCard(
    radius: 20,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pretend you work at the counter. Use this coupon for:',
          style: TextStyle(color: AppColors.textBody, height: 1.4),
        ),
        const SizedBox(height: 14),
        BrandButton(
          label: 'Vehicle inspection',
          height: 46,
          secondary: true,
          onPressed: () => onUse('inspection'),
        ),
        const SizedBox(height: 10),
        BrandButton(
          label: 'General service',
          height: 46,
          secondary: true,
          onPressed: () => onUse('service'),
        ),
      ],
    ),
  );
}

class PracticeTag extends StatelessWidget {
  const PracticeTag({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.warning,
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Text(
      'Practice',
      style: TextStyle(
        color: Color(0xFF2B1D00),
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
