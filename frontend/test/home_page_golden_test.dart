import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/app/router/app_router.dart';
import 'package:frontend/app/theme/app_theme.dart';
import 'package:frontend/core/api/api_client.dart';
import 'package:frontend/core/branding/brand_config.dart';
import 'package:frontend/core/branding/brand_providers.dart';
import 'package:frontend/core/branding/tenant_bootstrap.dart';
import 'package:frontend/features/auth/providers/auth_provider.dart';
import 'package:frontend/features/collections/presentation/pages/collection_list_page.dart';
import 'package:frontend/features/collections/providers/collection_provider.dart';
import 'package:frontend/features/home/presentation/pages/home_page.dart';
import 'package:frontend/features/home/presentation/widgets/home_scene.dart';
import 'package:frontend/features/recipes/models/recipe.dart';
import 'package:frontend/features/recipes/providers/recipe_provider.dart';
import 'package:frontend/features/recipes/repositories/recipe_repository.dart';
import 'package:frontend/features/recipes/services/recipe_service.dart';
import 'package:frontend/features/recipes/services/cooking_progress_store.dart';
import 'package:frontend/features/subscription/providers/subscription_provider.dart';

void main() {
  testWidgets('a slow home request offers an isolated shopping demo',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 844);
    await tester.pumpWidget(_homeApp(_HomeFixtureState.loading));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Скласти список'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Завантажуємо каталог…'), findsOneWidget);
    expect(find.text('Повторити'), findsNothing);
    final open = find.text('Скласти список');
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.textContaining('не рецепт автора'), findsOneWidget);
    expect(find.textContaining('Паста · 200 г'), findsOneWidget);
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Паста · 400 г'), findsOneWidget);
    await tester.tap(find.text('Паста'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Паста · 400 г'), findsNothing);
    expect(find.textContaining('Томати · 600 г'), findsOneWidget);
    for (final item in ['Томати', 'Пармезан']) {
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }
    expect(find.text('Усе є вдома!'), findsOneWidget);
    await tester.tap(find.byTooltip('Закрити приклад'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.textContaining('Паста · 200 г'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a late successful Home response replaces the preview with real recipes',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1280, 1000);
    await tester.pumpWidget(_homeApp(
      _HomeFixtureState.loading,
      disableAnimations: true,
    ));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomePage)),
      listen: false,
    );
    final service = container.read(recipeServiceProvider) as _HomeRecipeService;
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Скласти список'), findsOneWidget);
    service._loading.complete(_recipes);
    await tester.pumpAndSettle();
    expect(find.text('Скласти список'), findsNothing);
    expect(find.text('Повторити'), findsNothing);
    expect(find.byKey(const ValueKey('home-editorial-hero-reveal')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('recipe-card-hover-home-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home keeps retry and demo available on compact and wide screens',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    for (final width in [390.0, 768.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpWidget(_homeApp(_HomeFixtureState.error));
      await tester.pumpAndSettle();
      expect(find.text('Каталог тимчасово недоступний'), findsOneWidget);
      expect(find.text('Скласти список'), findsOneWidget);
      final retry = find.text('Повторити');
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text('Повторити'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'width: $width');
    }
  });

  testWidgets('collections restore the live catalogue when retry succeeds',
      (tester) async {
    var requests = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        tenantBootstrapProvider.overrideWithValue(_bootstrap),
        collectionListProvider.overrideWith((_) async {
          if (++requests == 1) throw Exception('offline');
          return const [];
        }),
      ],
      child: MaterialApp(
        theme: AppThemeV2.light(_brandConfig),
        home: const CollectionListPage(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Скласти список'), findsOneWidget);
    await tester.tap(find.text('Повторити'));
    await tester.pumpAndSettle();
    expect(requests, 2);
    expect(find.text('Колекції готуються'), findsOneWidget);
    expect(find.text('Скласти список'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home state goldens at handoff breakpoints', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final state in _HomeFixtureState.values) {
      for (final width in [390.0, 768.0, 1280.0]) {
        tester.view.physicalSize = Size(width, 1000);
        await tester.pumpWidget(_homeApp(
          state,
          disableAnimations: state == _HomeFixtureState.data,
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        await expectLater(
          find.byType(AdaptiveNavigationShell),
          matchesGoldenFile(
            'goldens/home_${state.name}_${width.toInt()}.png',
          ),
        );
        expect(tester.takeException(), isNull,
            reason: '${state.name} at $width');
      }
    }
  }, tags: 'golden');

  testWidgets('editorial sections reveal without changing their layout',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1280, 1000);

    await tester.pumpWidget(_homeApp(_HomeFixtureState.data));
    await tester.pump();

    final heroFinder = find.byKey(
      const ValueKey('home-editorial-hero-fade'),
    );
    final premiumFinder = find.byKey(
      const ValueKey('premium-collection-fade'),
    );
    final heroSize = tester.getSize(heroFinder);
    final premiumSize = tester.getSize(premiumFinder);
    expect(tester.widget<FadeTransition>(heroFinder).opacity.value, 0);
    expect(tester.widget<FadeTransition>(premiumFinder).opacity.value, 0);

    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.widget<FadeTransition>(heroFinder).opacity.value, 1);
    expect(tester.widget<FadeTransition>(premiumFinder).opacity.value, 1);
    expect(tester.getSize(heroFinder), heroSize);
    expect(tester.getSize(premiumFinder), premiumSize);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pointer hover enriches a recipe card without resizing it',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1280, 1000);

    await tester.pumpWidget(
      _homeApp(_HomeFixtureState.data, disableAnimations: true),
    );
    await tester.pump();

    final cardFinder = find.byKey(
      const ValueKey('recipe-card-hover-home-1'),
    );
    await tester.ensureVisible(cardFinder);
    await tester.pump();
    final idleSize = tester.getSize(cardFinder);

    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(cardFinder));
    await tester.pump();

    final imageScale = find.byKey(
      const ValueKey('recipe-card-image-scale-home-1'),
    );
    final arrow = find.byKey(
      const ValueKey('recipe-card-arrow-home-1'),
    );
    expect(tester.widget<AnimatedScale>(imageScale).scale, 1.025);
    expect(tester.widget<AnimatedOpacity>(arrow).opacity, 1);
    expect(
      find.descendant(
        of: cardFinder,
        matching: find.byKey(
          const ValueKey('recipe-card-open-badge-home-1'),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: cardFinder,
        matching: find.text('30 хв  ·  Вечеря  ·  Італійська'),
      ),
      findsOneWidget,
    );
    expect(tester.getSize(cardFinder), idleSize);

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(tester.widget<AnimatedScale>(imageScale).scale, 1);
    expect(tester.widget<AnimatedOpacity>(arrow).opacity, 0);
    expect(
      find.descendant(
        of: cardFinder,
        matching: find.text('30 хв  ·  Італійська'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Premium showcase confirms activation before navigation',
      (tester) async {
    var unlocks = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppThemeV2.light(_brandConfig),
      home: Scaffold(
        body: SizedBox(
          width: 390,
          child: BrandCourseCard(
            courseName: 'Майстерня Олександра',
            locked: true,
            onOpen: () {},
            onUnlock: () => unlocks++,
            fallbackRecipes: _recipes,
          ),
        ),
      ),
    ));

    await tester.tap(
      find.byKey(const ValueKey('premium-collection-showcase')),
    );
    await tester.pump();

    expect(find.text('Відкриваємо…'), findsOneWidget);
    expect(unlocks, 0);

    await tester.pump(const Duration(milliseconds: 180));
    expect(unlocks, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home builds shelves from cooking, duration and saved signals',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 1000);
    final staleSnapshot = Recipe.fromJson(
      Map<String, dynamic>.from(_recipes[1].toJson())
        ..['title'] = 'Стара назва рецепта',
    );
    final progress = CookingProgress(
      recipe: staleSnapshot,
      step: 0,
      updatedAt: DateTime.utc(2026, 9, 6),
    );

    await tester.pumpWidget(_homeApp(
      _HomeFixtureState.data,
      disableAnimations: true,
      cookingProgress: progress,
      savedRecipes: [_recipes.first],
    ));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('home-personalized-sections')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('home-resume-cooking')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-resume-cooking')),
        matching: find.text('Авторський рецепт 2'),
      ),
      findsOneWidget,
    );
    expect(find.text('Стара назва рецепта'), findsNothing);
    expect(
      find.byKey(const ValueKey('home-quick-recipe-shelf')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-saved-recipe-shelf')),
      findsOneWidget,
    );
    expect(find.text('Крок 1 з 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('discovery bar appears only after the hero leaves the viewport',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1280, 1000);

    await tester.pumpWidget(
      _homeApp(_HomeFixtureState.data, disableAnimations: true),
    );
    await tester.pump();

    final opacityFinder = find.byKey(const ValueKey('home-discovery-opacity'));
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0);
    expect(
      find.byKey(const ValueKey('home-sticky-discovery-bar')),
      findsOneWidget,
    );

    await tester.drag(
      find.byType(CustomScrollView),
      const Offset(0, -1200),
    );
    await tester.pump();

    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1);
    expect(find.byKey(const ValueKey('home-discovery-search')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('home-discovery-filters')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-discovery-scan')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('home-discovery-premium')), findsOneWidget);

    await tester.drag(
      find.byType(CustomScrollView),
      const Offset(0, 1200),
    );
    await tester.pump();
    await tester.pump();

    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0);
    expect(tester.takeException(), isNull);
  });
}

Widget _homeApp(
  _HomeFixtureState state, {
  bool disableAnimations = false,
  CookingProgress? cookingProgress,
  List<Recipe> savedRecipes = const [],
}) =>
    ProviderScope(
      overrides: [
        tenantBootstrapProvider.overrideWithValue(_bootstrap),
        authProvider.overrideWith((_) => AuthNotifier.testing()),
        isPremiumProvider.overrideWithValue(false),
        recipeServiceProvider.overrideWithValue(_HomeRecipeService(state)),
        activeCookingProgressProvider.overrideWith(
          (_) async => cookingProgress,
        ),
        favoriteRecipesProvider.overrideWith(
          (_) async => savedRecipes,
        ),
        collectionListProvider.overrideWith((_) async => const []),
      ],
      child: MaterialApp(
        theme: AppThemeV2.light(_brandConfig),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: const AdaptiveNavigationShell(
          selectedIndex: 0,
          onDestinationSelected: _ignoreDestination,
          child: HomePage(),
        ),
      ),
    );

void _ignoreDestination(int _) {}

enum _HomeFixtureState { data, loading, empty, error }

class _HomeRecipeService extends RecipeService {
  _HomeRecipeService(this.fixtureState)
      : super(ApiClient(
          baseUrl: 'https://example.invalid',
          tokenProvider: () async => null,
          tenantSlug: 'ohorodnik-oleksandr',
          locale: 'uk',
        ));

  final _HomeFixtureState fixtureState;
  final Completer<List<Recipe>> _loading = Completer<List<Recipe>>();

  @override
  Future<List<Recipe>> getRecipes({
    String? cuisine,
    String? category,
    int? difficulty,
    int? maxTime,
    bool? isFeatured,
    String? diet,
    int? minServings,
    int limit = 20,
    int offset = 0,
  }) {
    return switch (fixtureState) {
      _HomeFixtureState.data => Future.value(_recipes),
      _HomeFixtureState.loading => _loading.future,
      _HomeFixtureState.empty => Future.value(const []),
      _HomeFixtureState.error => Future.error(StateError('offline')),
    };
  }

  @override
  Future<Recipe> getRecipe(String id, {String? collectionId}) async =>
      _recipes.first;

  @override
  Future<List<Recipe>> getFeaturedRecipes() async => [_recipes.first];

  @override
  Future<List<Recipe>> getFavoriteRecipes() async => const [];

  @override
  Future<bool> setFavorite(String recipeId, bool isFavorite) async =>
      isFavorite;

  @override
  Future<void> toggleFavorite(String recipeId) async {}

  @override
  Future<void> recordHistory(String recipeId, String event) async {}

  @override
  Future<Recipe> createRecipe(Recipe recipe) async => recipe;

  @override
  Future<Recipe> updateRecipe(String id, Recipe recipe) async => recipe;

  @override
  Future<void> deleteRecipe(String id) async {}

  @override
  Future<List<Recipe>> searchRecipes(
    String query, {
    String? diet,
    CancelToken? cancelToken,
  }) async =>
      const [];

  @override
  Future<VoiceIntentSearchResult> searchVoiceIntent(
    String transcript, {
    CancelToken? cancelToken,
  }) async =>
      const VoiceIntentSearchResult(
        recipes: [],
        confirmationRequired: [],
      );

  @override
  Future<Map<String, dynamic>> getSearchFilterOptions() async => const {};
}

final _recipes = List.generate(5, (index) {
  final featured = index == 0;
  return Recipe(
    id: 'home-$index',
    title: featured
        ? 'Капрезе 2.0 з фаршированим томатом'
        : 'Авторський рецепт ${index + 1}',
    description:
        'Сезонна страва від Олександра з простими кроками та чесним смаком.',
    chefId: 'chef',
    cuisine: index.isEven ? 'Українська' : 'Італійська',
    category: 'Вечеря',
    difficulty: 2,
    prepTimeMinutes: 10,
    cookTimeMinutes: 20,
    totalTimeMinutes: 30,
    servings: 4,
    ingredients: const [],
    instructions: const ['Підготуйте продукти.', 'Завершіть страву.'],
    images: const [],
    tags: const ['seasonal'],
    isFeatured: featured,
    createdAt: DateTime(2026, 7, 19),
    updatedAt: DateTime(2026, 7, 19),
  );
});

const _brandConfig = BrandConfig(
  schemaVersion: 1,
  tenantSlug: 'ohorodnik-oleksandr',
  locale: 'uk',
  brand: BrandDetails(
    name: 'Огороднік Олександр',
    creatorName: 'Олександр',
    avatar: 'PENDING:/avatar.png',
    accent: '#7A1823',
    font: 'serif',
    voice: BrandVoice(
      greeting: 'Готувати — це любити.',
      loginTitle: 'Готуйте з Олександром',
      paywallTitle: 'Колекції Олександра',
      courseName: 'Майстерня Олександра',
    ),
    derived: DerivedBrandColors(
      accentPressed: '#6B0417',
      accentOnDark: '#C45E60',
      onAccent: '#FFFFFF',
      lightCtaMode: 'accentFill',
    ),
    heroPhotos: [],
    courseTag: 'maisternia-oleksandra',
  ),
);

const _bootstrap = TenantBootstrap(
  tenantSlug: 'ohorodnik-oleksandr',
  brandConfig: _brandConfig,
  configVersion: 'home-golden',
);
