import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:vehnway/Pages/bazaar/bazaar_partners.dart';
import 'package:vehnway/Pages/bazaar/coupon_ticket.dart';
import 'package:vehnway/Pages/bazaar/partner_webview_page.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/services/supabase/bazaar_service.dart';

class BazaarNote extends StatelessWidget {
  const BazaarNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: Text(text, style: TextStyle(color: AppColors.textMuted)),
  );
}

/// Tapping a service again clears the filter.
class ServiceFilter extends StatelessWidget {
  const ServiceFilter({
    super.key,
    required this.selected,
    required this.onChanged,
  });
  final PartnerService? selected;
  final ValueChanged<PartnerService?> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final service in PartnerService.values)
        _ServiceButton(
          service: service,
          selected: selected == service,
          onTap: () => onChanged(selected == service ? null : service),
        ),
    ],
  );
}

class _ServiceButton extends StatelessWidget {
  const _ServiceButton({
    required this.service,
    required this.selected,
    required this.onTap,
  });
  final PartnerService service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 104,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? const Color(0xFF6D3BDB) : AppColors.cardFill,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Icon(
                service.icon,
                size: 28,
                color: selected ? Colors.white : AppColors.heroPink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              service.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? AppColors.text : AppColors.textBody,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PartnerCard extends StatelessWidget {
  const PartnerCard({
    super.key,
    required this.partner,
    required this.filter,
    required this.onTap,
  });
  final BazaarPartner partner;
  final PartnerService? filter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassCard(
    radius: 22,
    padding: const EdgeInsets.all(16),
    onTap: onTap,
    child: Column(
      children: [
        Row(
          children: [
            PartnerMark(partner, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    partner.name,
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    partner.about,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: AppColors.cardBorder),
        for (final service in PartnerService.values)
          if (partner.fullPct(service) > 0 &&
              (filter == null || filter == service))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Icon(service.icon, size: 18, color: AppColors.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      service.label,
                      style: TextStyle(color: AppColors.textBody, fontSize: 14),
                    ),
                  ),
                  Text(
                    'Up to ${shortNumber(partner.fullPct(service))}% off',
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        if (partner.url case final url?) ...[
          const SizedBox(height: 14),
          _WebsiteLink(name: partner.name, url: url),
        ],
      ],
    ),
  );
}

/// The company's address on the web, as a button of its own inside the card.
class _WebsiteLink extends StatelessWidget {
  const _WebsiteLink({required this.name, required this.url});
  final String name;
  final String url;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Open $name website',
    excludeSemantics: true,
    child: Material(
      color: AppColors.heroPink.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPartnerSite(context, name, url),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              const Icon(
                Icons.language_rounded,
                size: 19,
                color: AppColors.heroPink,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  Uri.parse(url).host.replaceFirst('www.', ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color:
                        AppColors.isLight
                            ? AppColors.brandPink
                            : AppColors.heroPink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_outward_rounded,
                size: 18,
                color: AppColors.heroPink,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CouponRow extends StatelessWidget {
  const CouponRow({
    super.key,
    required this.coupon,
    required this.partner,
    required this.onTap,
  });
  final BazaarCoupon coupon;
  final BazaarPartner partner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('d MMM yyyy');
    return Opacity(
      opacity: coupon.isReady ? 1 : 0.55,
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Row(
          children: [
            PartnerMark(partner),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    partner.name,
                    style: TextStyle(
                      color: AppColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${shortNumber(coupon.inspectionPct)}% inspection or '
                    '${shortNumber(coupon.servicePct)}% service',
                    style: TextStyle(color: AppColors.textBody, fontSize: 13),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    coupon.isUsed
                        ? 'Used on ${date.format(coupon.usedAt!)}'
                        : coupon.isExpired
                        ? 'Expired on ${date.format(coupon.expiresAt)}'
                        : 'Valid till ${date.format(coupon.expiresAt)}',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
