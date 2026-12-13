import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/tokens/app_tokens.dart';
import '../../../../core/widgets/design_system.dart';

/// The catalogue and its entitlement rules remain server-owned. This small
/// example only exercises portions and pantry math in memory. It never creates
/// a Recipe, claims an author, reads private data or touches the shopping API.
class CatalogueStandby extends StatefulWidget {
  const CatalogueStandby.loading({
    super.key,
    required Widget placeholder,
  })  : _placeholder = placeholder,
        _retry = null;

  const CatalogueStandby.unavailable({
    super.key,
    required VoidCallback onRetry,
  })  : _placeholder = null,
        _retry = onRetry;

  final Widget? _placeholder;
  final VoidCallback? _retry;

  @override
  State<CatalogueStandby> createState() => _CatalogueStandbyState();
}

class _CatalogueStandbyState extends State<CatalogueStandby> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(CatalogueStandby oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget._retry == null) != (widget._retry == null)) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _slow = false;
    if (widget._placeholder != null) {
      // Preserve the normal short-load experience without flashing a demo.
      _timer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _slow = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = widget._placeholder;
    if (!_slow && placeholder != null) return placeholder;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final retry = widget._retry;
    final panel = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  Text(
                    retry == null
                        ? 'Завантажуємо каталог…'
                        : 'Каталог тимчасово недоступний',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (retry != null)
                    AppButton(
                      label: 'Повторити',
                      variant: AppButtonVariant.secondary,
                      onPressed: retry,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withOpacity(.055),
                  borderRadius: AppRadius.lg,
                  border: Border.all(color: accent.withOpacity(.18)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.shopping_basket_outlined,
                          color: accent, size: 32),
                      const SizedBox(height: AppSpacing.md),
                      Text('ДЕМО  /  СПИСОК ПОКУПОК',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: accent)),
                      const SizedBox(height: AppSpacing.xs),
                      Text('Паста з томатами',
                          style: theme.textTheme.headlineSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Оберіть кількість порцій і позначте, що вже є вдома. '
                        'У списку залишиться тільки те, що треба купити.',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AppButton(
                        label: 'Скласти список',
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          useRootNavigator: true,
                          useSafeArea: true,
                          isScrollControlled: true,
                          constraints: const BoxConstraints(maxWidth: 580),
                          builder: (_) => const _ShoppingExample(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // A mobile Home sliver is already inside a scroll view. The collections
    // body and desktop Home give us a bounded, independently scrollable pane.
    return LayoutBuilder(
      builder: (_, box) => box.hasBoundedHeight
          ? SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(), child: panel)
          : panel,
    );
  }
}

class _ShoppingExample extends StatefulWidget {
  const _ShoppingExample();

  @override
  State<_ShoppingExample> createState() => _ShoppingExampleState();
}

class _ShoppingExampleState extends State<_ShoppingExample> {
  static const _gramsPerPortion = {
    'Паста': 100,
    'Томати': 150,
    'Пармезан': 20,
  };
  final _atHome = <String>{};
  int _portions = 2;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = [
      for (final entry in _gramsPerPortion.entries)
        if (!_atHome.contains(entry.key))
          '${entry.key} · ${entry.value * _portions} г',
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text('Паста з томатами',
                    style: theme.textTheme.headlineSmall),
              ),
              AppIconButton(
                icon: Icons.close,
                tooltip: 'Закрити приклад',
                onPressed: () => Navigator.pop(context),
              ),
            ]),
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Демонстрація, не рецепт автора. Зміни не зберігаються.',
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Порції', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Wrap(spacing: AppSpacing.xs, children: [
              for (final count in [1, 2, 4, 6])
                ChoiceChip(
                  label: Text('$count'),
                  selected: count == _portions,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _portions = count),
                ),
            ]),
            const SizedBox(height: AppSpacing.md),
            Text('Вже є вдома', style: theme.textTheme.titleMedium),
            for (final ingredient in _gramsPerPortion.keys)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(ingredient),
                value: _atHome.contains(ingredient),
                onChanged: (available) => setState(() {
                  if (available == true) {
                    _atHome.add(ingredient);
                  } else {
                    _atHome.remove(ingredient);
                  }
                }),
              ),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            Text('Треба купити', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              liveRegion: true,
              child: Text(
                missing.isEmpty ? 'Усе є вдома!' : missing.join('\n'),
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
