import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data/api_service.dart';
import 'data/models.dart';
import 'navigation/app_navigation.dart';
import 'payments/subscription_service.dart';
import 'services/tracked_companies_service.dart';
import 'widgets/common_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  try {
    await TrackedCompaniesService.instance.load();
  } catch (_) {
    // Start with an empty tracked list if storage is unavailable.
  }
  try {
    await SubscriptionService.instance.initialize();
  } catch (_) {
    // Treat as free if subscription initialization fails.
  }
  runApp(const AppMineApp());
}

class AppMineApp extends StatelessWidget {
  const AppMineApp({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = GoogleFonts.interTextTheme();
    return MaterialApp(
      title: 'LAYMARKS',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3069E0)),
        textTheme: textTheme,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3069E0),
          brightness: Brightness.dark,
        ),
        textTheme: textTheme,
        useMaterial3: true,
      ),
      initialRoute: AppRoutes.splash,
      routes: {
        AppRoutes.splash: (_) => const SplashScreen(),
        AppRoutes.dashboard: (_) => const DashboardScreen(),
        AppRoutes.news: (_) => const NewsScreen(),
        AppRoutes.companies: (_) => const CompaniesScreen(),
        AppRoutes.saved: (_) => const SavedScreen(),
      },
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _navTimer = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppBackdrop(
      child: Center(
        child: Text(
          'LAYMARKS',
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 1.8,
          ),
        ),
      ),
    );
  }
}

/// Dashboard: shows only the companies the user tracks. Data is fetched once
/// when the screen opens (or the tracked list changes) and when the user taps
/// refresh. There is no automatic or live updating.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ApiService _api = ApiService();
  final TrackedCompaniesService _tracked = TrackedCompaniesService.instance;
  Future<List<QuoteItem>>? _future;
  String _loadedKey = '';
  String? _focusSymbol;

  @override
  void initState() {
    super.initState();
    _tracked.companies.addListener(_onTrackedChanged);
    _reload();
  }

  @override
  void dispose() {
    _tracked.companies.removeListener(_onTrackedChanged);
    super.dispose();
  }

  void _onTrackedChanged() {
    if (_tracked.symbols.join(',') != _loadedKey) {
      setState(_reload);
    }
  }

  void _reload() {
    final symbols = _tracked.symbols;
    _loadedKey = symbols.join(',');
    if (_focusSymbol != null && !symbols.contains(_focusSymbol)) {
      _focusSymbol = null;
    }
    _future = _api.fetchQuotes(symbols);
  }

  @override
  Widget build(BuildContext context) {
    return AppBackdrop(
      child: ResponsiveScaffold(
        selected: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TopBar(
                title: 'My Companies',
                actions: [
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: _tracked.symbols.isEmpty
                        ? null
                        : () => setState(_reload),
                  ),
                  IconButton(
                    tooltip: 'Manage tracked companies',
                    icon: const Icon(Icons.tune),
                    onPressed: () => AppNavigation.go(context, 3),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(child: _buildBody(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_tracked.symbols.isEmpty) {
      return _EmptyTracking(
        message:
            'You are not tracking any companies yet. Add the companies you care about and LAYMARKS will show only those.',
        onAdd: () => AppNavigation.go(context, 3),
      );
    }
    return FutureBuilder<List<QuoteItem>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorState(
            title: 'Could not load your companies',
            details: '${snapshot.error}',
            onRetry: () => setState(_reload),
          );
        }
        final quotes = snapshot.data ?? [];
        final focusSymbol =
            _focusSymbol ?? (quotes.isNotEmpty ? quotes.first.symbol : null);
        final focus = quotes
            .where((q) => q.symbol == focusSymbol)
            .cast<QuoteItem?>()
            .firstWhere((_) => true, orElse: () => null);

        final list = GlassPanel(
          child: ListView.separated(
            itemCount: quotes.length,
            separatorBuilder: (_, index) => const Divider(),
            itemBuilder: (context, index) {
              final item = quotes[index];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                selected: item.symbol == focusSymbol,
                title: Text('${item.name} (${item.symbol})'),
                subtitle: Text('Vol ${item.volume.toStringAsFixed(0)}'),
                onTap: () => setState(() => _focusSymbol = item.symbol),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('\$${item.price.toStringAsFixed(2)}'),
                    Text(
                      '${item.changesPercentage.toStringAsFixed(2)}%',
                      style: TextStyle(
                        color: item.change >= 0 ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
        final panel = _FocusPanel(
          key: ValueKey(focus?.symbol),
          api: _api,
          focus: focus,
        );

        return LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: list),
                  const SizedBox(width: 12),
                  Expanded(child: panel),
                ],
              );
            }
            return ListView(
              children: [
                SizedBox(height: 320, child: list),
                const SizedBox(height: 12),
                panel,
              ],
            );
          },
        );
      },
    );
  }
}

class _FocusPanel extends StatefulWidget {
  const _FocusPanel({super.key, required this.api, required this.focus});

  final ApiService api;
  final QuoteItem? focus;

  @override
  State<_FocusPanel> createState() => _FocusPanelState();
}

class _FocusPanelState extends State<_FocusPanel> {
  Future<CompanyProfile?>? _profile;

  @override
  void initState() {
    super.initState();
    final focus = widget.focus;
    if (focus != null) _profile = widget.api.fetchCompanyProfile(focus.symbol);
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.focus;
    return ValueListenableBuilder<bool>(
      valueListenable: SubscriptionService.instance.isPremium,
      builder: (context, premium, _) {
        return GlassPanel(
          child: FutureBuilder<CompanyProfile?>(
            future: _profile,
            builder: (context, snapshot) {
              final profile = snapshot.data;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Company details',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (focus == null)
                    const Text('No quote available')
                  else ...[
                    Text('${focus.name} (${focus.symbol})'),
                    const SizedBox(height: 6),
                    Text('\$${focus.price.toStringAsFixed(2)}'),
                    Text(
                      'Change ${focus.changesPercentage.toStringAsFixed(2)}%',
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator()
                  else if (profile != null) ...[
                    Text(
                      profile.industry.isEmpty
                          ? 'Industry unavailable'
                          : profile.industry,
                    ),
                    const SizedBox(height: 4),
                    Text(profile.website),
                    if (!premium) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Premium unlocks CEO, valuation and 52-week range.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: () => SubscriptionService.instance
                            .presentPaywall(context),
                        child: const Text('Upgrade to Premium'),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Text('Sector: ${profile.sector}'),
                      const SizedBox(height: 6),
                      Text('CEO: ${profile.ceo}'),
                      const SizedBox(height: 6),
                      Text(
                        'Market Cap: \$${profile.marketCap.toStringAsFixed(0)}',
                      ),
                      const SizedBox(height: 6),
                      Text('P/E: ${profile.pe.toStringAsFixed(2)}'),
                      const SizedBox(height: 6),
                      Text('EPS: ${profile.eps.toStringAsFixed(2)}'),
                      const SizedBox(height: 6),
                      Text(
                        '52-week: \$${profile.yearLow.toStringAsFixed(2)} - \$${profile.yearHigh.toStringAsFixed(2)}',
                      ),
                    ],
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// News for the tracked companies only. Loaded on open and on refresh.
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  final ApiService _api = ApiService();
  final TrackedCompaniesService _tracked = TrackedCompaniesService.instance;
  late Future<List<NewsArticle>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = _api.fetchCompanyNews(_tracked.symbols);
  }

  @override
  Widget build(BuildContext context) {
    return AppBackdrop(
      child: ResponsiveScaffold(
        selected: 1,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TopBar(
                title: 'Company News',
                actions: [
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: _tracked.symbols.isEmpty
                        ? null
                        : () => setState(_reload),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _tracked.symbols.isEmpty
                    ? _EmptyTracking(
                        message:
                            'News here only covers the companies you track. Add a company to see its news.',
                        onAdd: () => AppNavigation.go(context, 3),
                      )
                    : FutureBuilder<List<NewsArticle>>(
                        future: _future,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (snapshot.hasError) {
                            return _ErrorState(
                              title: 'News failed to load',
                              details: '${snapshot.error}',
                              onRetry: () => setState(_reload),
                            );
                          }
                          final news = snapshot.data ?? [];
                          if (news.isEmpty) {
                            return const Center(
                              child: Text(
                                'No recent articles for your companies',
                              ),
                            );
                          }
                          return _buildNews(context, news);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNews(BuildContext context, List<NewsArticle> news) {
    return ValueListenableBuilder<bool>(
      valueListenable: SubscriptionService.instance.isPremium,
      builder: (context, premium, _) {
        const int freeLimit = 12;
        final int limit = premium
            ? news.length
            : news.length.clamp(0, freeLimit);
        final visible = news.take(limit).toList();

        return Column(
          children: [
            if (!premium && news.length > visible.length) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Upgrade to Premium to unlock more news articles.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () =>
                          SubscriptionService.instance.presentPaywall(context),
                      child: const Text('Upgrade'),
                    ),
                  ],
                ),
              ),
            ],
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 440,
                  childAspectRatio: 1.3,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: visible.length,
                itemBuilder: (context, index) {
                  final article = visible[index];
                  return NewsCard(
                    article: article,
                    onOpen: () => _openUrl(article.url),
                    onDetails: () => _showDetails(context, article),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _showDetails(BuildContext context, NewsArticle article) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(article.title),
        content: Text(
          article.content.isEmpty ? article.description : article.content,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _openUrl(article.url);
            },
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

/// Companies: search for a company and track it. Nothing loads until the
/// user searches.
class CompaniesScreen extends StatefulWidget {
  const CompaniesScreen({super.key});

  @override
  State<CompaniesScreen> createState() => _CompaniesScreenState();
}

class _CompaniesScreenState extends State<CompaniesScreen> {
  final ApiService _api = ApiService();

  @override
  Widget build(BuildContext context) {
    return AppBackdrop(
      child: ResponsiveScaffold(
        selected: 2,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const TopBar(title: 'Find Companies'),
              const SizedBox(height: 14),
              Expanded(child: _CompanySearch(api: _api)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tracking: the setting where users choose which companies to follow.
class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  final ApiService _api = ApiService();

  @override
  Widget build(BuildContext context) {
    return AppBackdrop(
      child: ResponsiveScaffold(
        selected: 3,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TopBar(title: 'Tracked Companies'),
              const SizedBox(height: 6),
              Text(
                'LAYMARKS only shows prices and news for the companies listed here.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final tracked = const _TrackedList();
                    final search = _CompanySearch(api: _api);
                    if (c.maxWidth >= 900) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: tracked),
                          const SizedBox(width: 12),
                          Expanded(child: search),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Expanded(child: tracked),
                        const SizedBox(height: 12),
                        Expanded(child: search),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackedList extends StatelessWidget {
  const _TrackedList();

  @override
  Widget build(BuildContext context) {
    final service = TrackedCompaniesService.instance;
    return GlassPanel(
      child: ValueListenableBuilder<List<TrackedCompany>>(
        valueListenable: service.companies,
        builder: (context, companies, _) {
          if (companies.isEmpty) {
            return const Center(
              child: Text('No companies yet. Search to add one.'),
            );
          }
          return ListView.separated(
            itemCount: companies.length,
            separatorBuilder: (_, index) => const Divider(),
            itemBuilder: (context, index) {
              final company = companies[index];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(company.name),
                subtitle: Text(company.symbol),
                trailing: IconButton(
                  tooltip: 'Stop tracking',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => service.remove(company.symbol),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Search box with results; each result can be tracked or untracked.
class _CompanySearch extends StatefulWidget {
  const _CompanySearch({required this.api});

  final ApiService api;

  @override
  State<_CompanySearch> createState() => _CompanySearchState();
}

class _CompanySearchState extends State<_CompanySearch> {
  Future<List<CompanySearchItem>>? _future;
  String _query = '';

  void _search(String q) {
    final query = q.trim();
    setState(() {
      _query = query;
      _future = query.isEmpty ? null : widget.api.searchCompanies(query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = TrackedCompaniesService.instance;
    return GlassPanel(
      child: Column(
        children: [
          TextField(
            onSubmitted: _search,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search by company name or ticker...',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _future == null
                ? const Center(
                    child: Text('Search for a company to track it.'),
                  )
                : FutureBuilder<List<CompanySearchItem>>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return _ErrorState(
                          title: 'Search failed',
                          details: '${snapshot.error}',
                          onRetry: () => _search(_query),
                        );
                      }
                      final items = snapshot.data ?? [];
                      if (items.isEmpty) {
                        return Center(child: Text('No results for "$_query"'));
                      }
                      return ValueListenableBuilder<List<TrackedCompany>>(
                        valueListenable: service.companies,
                        builder: (context, _, _) => ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, index) => const Divider(),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final tracked = service.isTracked(item.symbol);
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${item.name} (${item.symbol})'),
                              subtitle: Text(item.exchange),
                              onTap: () => _showCompanyDetails(
                                context,
                                widget.api,
                                item,
                              ),
                              trailing: tracked
                                  ? OutlinedButton.icon(
                                      onPressed: () =>
                                          service.remove(item.symbol),
                                      icon: const Icon(Icons.check),
                                      label: const Text('Tracking'),
                                    )
                                  : FilledButton.icon(
                                      onPressed: () =>
                                          service.add(item.symbol, item.name),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Track'),
                                    ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showCompanyDetails(
  BuildContext context,
  ApiService api,
  CompanySearchItem item,
) async {
  final profile = await api.fetchCompanyProfile(item.symbol);
  final quote = await api.fetchQuote(item.symbol);
  if (!context.mounted) return;
  final priceText = quote == null
      ? 'N/A'
      : '\$${quote.price.toStringAsFixed(2)}';
  final bool premium = SubscriptionService.instance.isPremium.value;
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('${item.name} (${item.symbol})'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Exchange: ${item.exchange}'),
              const SizedBox(height: 8),
              Text('Price: $priceText'),
              const SizedBox(height: 8),
              Text(profile?.description ?? 'No profile information available.'),
              if (profile != null && premium) ...[
                const SizedBox(height: 12),
                Text('Sector: ${profile.sector}'),
                const SizedBox(height: 6),
                Text('Industry: ${profile.industry}'),
                const SizedBox(height: 6),
                Text('CEO: ${profile.ceo}'),
                const SizedBox(height: 6),
                Text('Website: ${profile.website}'),
                const SizedBox(height: 12),
                Text('Market Cap: \$${profile.marketCap.toStringAsFixed(0)}'),
                const SizedBox(height: 6),
                Text('P/E: ${profile.pe.toStringAsFixed(2)}'),
                const SizedBox(height: 6),
                Text('EPS: ${profile.eps.toStringAsFixed(2)}'),
                const SizedBox(height: 6),
                Text(
                  '52-week: \$${profile.yearLow.toStringAsFixed(2)} - \$${profile.yearHigh.toStringAsFixed(2)}',
                ),
              ],
              if (profile != null && !premium) ...[
                const SizedBox(height: 12),
                Text(
                  'Premium unlocks CEO, valuation (P/E, EPS), market cap, and 52-week range.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        ValueListenableBuilder<List<TrackedCompany>>(
          valueListenable: TrackedCompaniesService.instance.companies,
          builder: (context, _, _) {
            final service = TrackedCompaniesService.instance;
            final tracked = service.isTracked(item.symbol);
            return TextButton(
              onPressed: () => service.toggle(item.symbol, item.name),
              child: Text(tracked ? 'Stop tracking' : 'Track'),
            );
          },
        ),
        if (!premium)
          FilledButton(
            onPressed: () async {
              await SubscriptionService.instance.presentPaywall(context);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('Upgrade to Premium'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class _EmptyTracking extends StatelessWidget {
  const _EmptyTracking({required this.message, required this.onAdd});

  final String message;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star_border_rounded, size: 40),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Add companies'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.title,
    required this.details,
    required this.onRetry,
  });

  final String title;
  final String details;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: GlassPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(details, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
              if (!AppSecrets.isReady) ...[
                const SizedBox(height: 10),
                Text(
                  'Missing env keys: ${AppSecrets.missingKeys().join(', ')}',
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
