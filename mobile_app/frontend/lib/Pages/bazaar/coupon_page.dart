import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

/// One coupon, to show at the partner's counter.
class CouponPage extends StatelessWidget {
  const CouponPage({super.key, required this.coupon, required this.partner});
  final BazaarCoupon coupon;
  final BazaarPartner partner;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('d MMM yyyy');
    final faint = Colors.white.withValues(alpha: 0.85);
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: CouponTicket(
                  faded: !coupon.isReady,
                  top: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 36, 24, 18),
                    child: Column(
                      children: [
                        PartnerMark(partner.name, size: 68),
                        const SizedBox(height: 16),
                        Text(
                          partner.name,
                          style: BrandText.display(
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${shortNumber(coupon.inspectionPct)}% off a vehicle '
                          'inspection\nor ${shortNumber(coupon.servicePct)}% '
                          'off a general service',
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
                            coupon.displayCode,
                            style: BrandText.mono(
                              size: 30,
                              color: Colors.white,
                              weight: FontWeight.w700,
                              spacing: 2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        TicketButton(
                          onPressed:
                              coupon.isReady
                                  ? () {
                                    Clipboard.setData(
                                      ClipboardData(text: coupon.displayCode),
                                    );
                                    CustomSnackBar.showSuccess(
                                      context,
                                      'Code copied',
                                    );
                                  }
                                  : null,
                          child: Text(
                            coupon.isUsed
                                ? 'Already used'
                                : coupon.isExpired
                                ? 'Expired'
                                : 'Copy code',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          coupon.isUsed
                              ? 'Used on ${date.format(coupon.usedAt!)}'
                              : coupon.isExpired
                              ? 'Expired on ${date.format(coupon.expiresAt)}'
                              : 'Valid till ${date.format(coupon.expiresAt)}',
                          style: TextStyle(color: faint, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (coupon.isReady) ...[
                const SizedBox(height: 22),
                Text(
                  'Show this code at ${partner.name}. It works once, for one '
                  'of the two services.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, height: 1.5),
                ),
                const SizedBox(height: 8),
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
}
