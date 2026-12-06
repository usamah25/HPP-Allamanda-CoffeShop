import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Rich option descriptor for [EditorialSelectorField].
@immutable
class EditorialOption<T> {
  const EditorialOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.badge,
    this.badgeAccent = false,
    this.leadingIcon,
    this.enabled = true,
  });

  final T value;
  final String label;
  final String? subtitle;
  final String? badge;
  final bool badgeAccent;
  final IconData? leadingIcon;
  final bool enabled;
}

/// Modern, refined light-editorial selector replacing default Material dropdowns.
///
/// Opens an elevated rounded modal bottom sheet on narrow screens (`< 640px`)
/// and a sleek scaled editorial dialog with layered ambient shadow on wider
/// desktop/tablet screens. Includes optional instant search, item subtitles,
/// status badges, animated chevron, `#F26A1B` active check highlight, and an
/// optional pinned `+ Add` action footer.
class EditorialSelectorField<T> extends FormField<T> {
  EditorialSelectorField({
    super.key,
    required this.options,
    required this.onChanged,
    this.value,
    this.labelText,
    this.sheetTitle,
    this.sheetSubtitle,
    this.hintText = 'Pilih...',
    this.leadingIcon,
    this.searchable,
    this.searchHint = 'Cari pilihan...',
    this.addNewLabel,
    this.onAddNew,
    this.compact = false,
    super.enabled = true,
    super.validator,
    super.autovalidateMode,
  }) : super(
          initialValue: value,
          builder: (state) {
            final fieldState = state as _EditorialSelectorFieldState<T>;
            return fieldState._buildTrigger(state.context);
          },
        );

  final T? value;
  final List<EditorialOption<T>> options;
  final ValueChanged<T?>? onChanged;
  final String? labelText;
  final String? sheetTitle;
  final String? sheetSubtitle;
  final String hintText;
  final IconData? leadingIcon;

  /// Defaults to `true` automatically when `options.length >= 6`.
  final bool? searchable;
  final String searchHint;
  final String? addNewLabel;
  final Future<T?> Function()? onAddNew;
  final bool compact;

  @override
  FormFieldState<T> createState() => _EditorialSelectorFieldState<T>();
}

class _EditorialSelectorFieldState<T> extends FormFieldState<T> {
  bool _isOpen = false;
  bool _isHovered = false;

  @override
  EditorialSelectorField<T> get widget =>
      super.widget as EditorialSelectorField<T>;

  @override
  void didUpdateWidget(covariant EditorialSelectorField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setValue(widget.value);
        }
      });
    }
  }

  EditorialOption<T>? _findSelected() {
    final current = widget.value;
    for (final opt in widget.options) {
      if (opt.value == current) return opt;
    }
    return null;
  }

  Future<void> _openPicker() async {
    if (!widget.enabled || widget.onChanged == null || widget.options.isEmpty) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _isOpen = true);

    final showSearch = widget.searchable ?? (widget.options.length >= 6);
    final title = widget.sheetTitle ?? widget.labelText ?? 'Pilih Opsi';
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    final _PickerResult<T>? picked;
    try {
      if (isWide) {
        picked = await showGeneralDialog<_PickerResult<T>>(
          context: context,
          barrierDismissible: true,
          barrierLabel: 'Tutup pilihan',
          barrierColor: const Color(0x52111111),
          transitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (dialogContext, _, _) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 440,
                  maxHeight: 540,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.line),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1C111111),
                            blurRadius: 36,
                            offset: Offset(0, 16),
                          ),
                          BoxShadow(
                            color: Color(0x0A111111),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _EditorialPickerContent<T>(
                        title: title,
                        subtitle: widget.sheetSubtitle,
                        options: widget.options,
                        selectedValue: widget.value,
                        showSearch: showSearch,
                        searchHint: widget.searchHint,
                        addNewLabel: widget.addNewLabel,
                        hasAddNew: widget.onAddNew != null,
                        showDragHandle: false,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
          transitionBuilder: (_, animation, _, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
                child: child,
              ),
            );
          },
        );
      } else {
        picked = await showModalBottomSheet<_PickerResult<T>>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: const Color(0x5A111111),
          builder: (sheetContext) {
            final mq = MediaQuery.of(sheetContext);
            final maxH = (mq.size.height - mq.padding.top - 48)
                .clamp(280.0, mq.size.height * 0.78);
            return Padding(
              padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxH),
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x22111111),
                        blurRadius: 28,
                        offset: Offset(0, -6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SafeArea(
                    top: false,
                    child: _EditorialPickerContent<T>(
                      title: title,
                      subtitle: widget.sheetSubtitle,
                      options: widget.options,
                      selectedValue: widget.value,
                      showSearch: showSearch,
                      searchHint: widget.searchHint,
                      addNewLabel: widget.addNewLabel,
                      hasAddNew: widget.onAddNew != null,
                      showDragHandle: true,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isOpen = false);
      }
    }

    if (!mounted || picked == null) return;
    if (picked.triggerAddNew && widget.onAddNew != null) {
      final created = await widget.onAddNew!.call();
      if (!mounted || created == null) return;
      didChange(created);
      widget.onChanged?.call(created);
      return;
    }

    didChange(picked.value);
    widget.onChanged?.call(picked.value);
  }

  Widget _buildTrigger(BuildContext context) {
    final theme = Theme.of(context);
    final selected = _findSelected();
    final isDisabled = !widget.enabled || widget.onChanged == null;
    final hasErr = hasError;

    final borderColor = hasErr
        ? AppColors.danger
        : _isOpen
            ? AppColors.accent
            : _isHovered && !isDisabled
                ? const Color(0xFF2B2B2B)
                : const Color(0xFFE3E3E3);

    final bgColor = isDisabled
        ? AppColors.surface
        : _isOpen
            ? const Color(0xFFFFFCFA)
            : AppColors.background;

    final shadow = _isOpen
        ? const [
            BoxShadow(
              color: Color(0x1FF26A1B),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ]
        : _isHovered && !isDisabled
            ? const [
                BoxShadow(
                  color: Color(0x0D111111),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ]
            : const <BoxShadow>[];

    final effectiveIcon = selected?.leadingIcon ?? widget.leadingIcon;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          cursor:
              isDisabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: Semantics(
            button: true,
            enabled: !isDisabled,
            label: widget.labelText ?? widget.hintText,
            value: selected?.label ?? widget.hintText,
            child: GestureDetector(
              onTap: isDisabled ? null : _openPicker,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                constraints: BoxConstraints(
                  minHeight: widget.compact ? 46 : 54,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: widget.compact ? 8 : 10,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: borderColor,
                    width: _isOpen || hasErr ? 1.4 : 1.0,
                  ),
                  boxShadow: shadow,
                ),
                child: Row(
                  children: [
                    if (effectiveIcon != null) ...[
                      Icon(
                        effectiveIcon,
                        size: 18,
                        color: _isOpen
                            ? AppColors.accent
                            : isDisabled
                                ? AppColors.muted
                                : AppColors.ink,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.labelText != null &&
                              widget.labelText!.isNotEmpty) ...[
                            Text(
                              widget.labelText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                letterSpacing: 0.25,
                                fontWeight: FontWeight.w500,
                                color: hasErr
                                    ? AppColors.danger
                                    : _isOpen
                                        ? AppColors.accent
                                        : AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 1),
                          ],
                          Text(
                            selected?.label ?? widget.hintText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: selected != null
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: selected != null
                                  ? (isDisabled
                                      ? AppColors.muted
                                      : AppColors.ink)
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (selected?.badge != null &&
                        selected!.badge!.isNotEmpty &&
                        !widget.compact) ...[
                      const SizedBox(width: 8),
                      _OptionBadge(
                        label: selected.badge!,
                        accent: selected.badgeAccent,
                      ),
                    ],
                    const SizedBox(width: 8),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _isOpen
                            ? AppColors.accentSurface
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: AnimatedRotation(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        turns: _isOpen ? 0.5 : 0.0,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: _isOpen ? AppColors.accent : AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hasErr && errorText != null) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              errorText!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.danger,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PickerResult<T> {
  const _PickerResult.value(this.value) : triggerAddNew = false;
  const _PickerResult.addNew()
      : value = null,
        triggerAddNew = true;

  final T? value;
  final bool triggerAddNew;
}

class _EditorialPickerContent<T> extends StatefulWidget {
  const _EditorialPickerContent({
    required this.title,
    this.subtitle,
    required this.options,
    required this.selectedValue,
    required this.showSearch,
    required this.searchHint,
    this.addNewLabel,
    required this.hasAddNew,
    required this.showDragHandle,
  });

  final String title;
  final String? subtitle;
  final List<EditorialOption<T>> options;
  final T? selectedValue;
  final bool showSearch;
  final String searchHint;
  final String? addNewLabel;
  final bool hasAddNew;
  final bool showDragHandle;

  @override
  State<_EditorialPickerContent<T>> createState() =>
      _EditorialPickerContentState<T>();
}

class _EditorialPickerContentState<T>
    extends State<_EditorialPickerContent<T>> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _query.isEmpty
        ? widget.options
        : widget.options.where((o) {
            final hay = '${o.label} ${o.subtitle ?? ''} ${o.badge ?? ''}'
                .toLowerCase();
            return hay.contains(_query);
          }).toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showDragHandle)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCDCDC),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            widget.showDragHandle ? 10 : 16,
            12,
            10,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (widget.subtitle != null &&
                        widget.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup',
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  minimumSize: const Size(34, 34),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
        if (widget.showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (v) =>
                  setState(() => _query = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: widget.searchHint,
                filled: true,
                fillColor: AppColors.surface,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 19,
                  color: AppColors.muted,
                ),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: AppColors.muted,
                        ),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.line),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: AppColors.accent,
                    width: 1.2,
                  ),
                ),
              ),
            ),
          ),
        const Divider(height: 1, color: AppColors.line),
        Flexible(
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Text(
                    'Tidak ada pilihan yang cocok dengan "$_query".',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final opt = filtered[index];
                    final isSelected = opt.value == widget.selectedValue;
                    return Material(
                      color: isSelected
                          ? AppColors.accentSurface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        hoverColor: isSelected
                            ? AppColors.accentSurface
                            : AppColors.surface,
                        onTap: opt.enabled
                            ? () => Navigator.of(context)
                                .pop(_PickerResult<T>.value(opt.value))
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.accent.withValues(alpha: 0.35)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            children: [
                              if (opt.leadingIcon != null) ...[
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.accent
                                            .withValues(alpha: 0.14)
                                        : AppColors.surface,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    opt.leadingIcon,
                                    size: 16,
                                    color: isSelected
                                        ? AppColors.accent
                                        : AppColors.ink,
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      opt.label,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: opt.enabled
                                            ? AppColors.ink
                                            : AppColors.muted,
                                      ),
                                    ),
                                    if (opt.subtitle != null &&
                                        opt.subtitle!.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        opt.subtitle!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(fontSize: 11.5),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (opt.badge != null &&
                                  opt.badge!.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                _OptionBadge(
                                  label: opt.badge!,
                                  accent: opt.badgeAccent || isSelected,
                                ),
                              ],
                              const SizedBox(width: 8),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppColors.accent
                                      : Colors.transparent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.accent
                                        : const Color(0xFFD4D4D4),
                                    width: 1.4,
                                  ),
                                ),
                                child: isSelected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (widget.hasAddNew) ...[
          const Divider(height: 1, color: AppColors.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: TextButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(_PickerResult<T>.addNew()),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(
                widget.addNewLabel ?? 'Tambah pilihan baru',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _OptionBadge extends StatelessWidget {
  const _OptionBadge({
    required this.label,
    required this.accent,
  });

  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: accent
            ? AppColors.accent.withValues(alpha: 0.12)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: accent
              ? AppColors.accent.withValues(alpha: 0.3)
              : AppColors.line,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: accent ? AppColors.accent : AppColors.muted,
          letterSpacing: 0.15,
        ),
      ),
    );
  }
}
