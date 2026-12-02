import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Standard quick-fill suggestion chips for `source_note` (D-18, D-19).
const List<String> defaultSourceNoteSuggestions = <String>[
  'Perkiraan awal',
  'Wawancara karyawan',
  'Nota',
  'Stopwatch',
  'Tagihan',
];

/// Reusable Estimate/Actual toggle + required `source_note` field with suggestion chips (D-19).
///
/// Both `Estimasi` (`isEstimate = true`) and `Aktual` (`isEstimate = false`) require a
/// non-blank `source_note` at the UI & repository layers so every number stays traceable.
class SourceNoteSection extends StatelessWidget {
  const SourceNoteSection({
    super.key,
    required this.isEstimate,
    required this.onEstimateChanged,
    required this.controller,
    this.estimateKey,
    this.actualKey,
    this.fieldKey,
    this.suggestions = defaultSourceNoteSuggestions,
  });

  final bool isEstimate;
  final ValueChanged<bool> onEstimateChanged;
  final TextEditingController controller;
  final Key? estimateKey;
  final Key? actualKey;
  final Key? fieldKey;
  final List<String> suggestions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Status data & catatan sumber', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: _ModeChoiceButton(
                key: estimateKey,
                label: 'Estimasi',
                selected: isEstimate,
                onTap: () => onEstimateChanged(true),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _ModeChoiceButton(
                key: actualKey,
                label: 'Aktual (ada bukti)',
                selected: !isEstimate,
                onTap: () => onEstimateChanged(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          key: fieldKey,
          controller: controller,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: isEstimate
                ? 'Catatan sumber perkiraan (wajib)'
                : 'Catatan bukti fisik / sumber (wajib)',
            hintText: isEstimate
                ? 'Mis. Perkiraan awal atau Wawancara karyawan'
                : 'Mis. Nota Kopi Jaya 02/12 atau Tagihan PLN Nov',
          ),
          validator: (value) {
            if ((value?.trim() ?? '').isEmpty) {
              return isEstimate
                  ? 'Catatan sumber wajib diisi meski berstatus Estimasi'
                  : 'Data Aktual wajib menyertakan catatan bukti/sumber';
            }
            return null;
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final chip in suggestions)
              InkWell(
                key: Key('source_chip_$chip'),
                borderRadius: BorderRadius.circular(AppRadius.button),
                onTap: () => controller.text = chip,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(
                      chip,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ModeChoiceButton extends StatelessWidget {
  const _ModeChoiceButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.button),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
