import 'package:material_ui/material_ui.dart';

import '../../core/theme/manis_theme.dart';

// Brand-panel colours that exist only on the auth screens in the Figma
// hi-fi wireframes (UI-01 / Welcome); the rest come from ManisColors.
const authPanel = Color(0xFF54263C);
const authPanelTile = Color(0xFF6B3952);
const authPanelText = Color(0xFFF8E5EE);
const authPanelRule = Color(0xFF87536E);
const authPill = Color(0xFFEFD5E2);
const authPillText = Color(0xFF59243D);
const authNote = Color(0xFFF3E6EE);

/// "Booking as a customer?" note shown on every auth screen.
class CustomerBookingNote extends StatelessWidget {
  const CustomerBookingNote({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ManisSpace.s3),
      decoration: BoxDecoration(
        color: c.blushSoft,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Booking as a customer?',
            style: text.labelMedium?.copyWith(
              color: c.action,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Message by.cashlyn on WhatsApp to book. No MANIS account is needed.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Dark rose panel with the MANIS signature and tagline (UI-01 / UI-01 Create).
class AuthBrandPanel extends StatelessWidget {
  const AuthBrandPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 19),
      decoration: BoxDecoration(
        color: authPanel,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: authPill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Semantics(
              label: 'MANIS',
              excludeSemantics: true,
              child: Text(
                'M A N I S',
                style: text.labelMedium?.copyWith(
                  color: authPillText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 11),
          Text(
            'Manicure Appointment Management and Inventory System',
            textAlign: TextAlign.center,
            style: text.labelLarge?.copyWith(color: authPanelText),
          ),
        ],
      ),
    );
  }
}

/// White rounded card that holds an auth form.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Field with its label above, as in the wireframes ("Email" over a box
/// reading "Enter your email").
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.validator,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
  });

  final String label, hint;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = ManisColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: text.labelMedium?.copyWith(
            color: c.inkMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          obscureText: obscure,
          validator: validator,
          keyboardType: keyboardType,
          autofillHints: autofillHints,
          textInputAction: textInputAction,
          onFieldSubmitted: onSubmitted,
          decoration: InputDecoration(hintText: hint, suffixIcon: suffix),
        ),
      ],
    );
  }
}
