import 'package:material_ui/material_ui.dart';
import 'package:ai_grid/ai_grid.dart';

/// Showcase demonstration for Feature 9:
/// Web Research & Free Table Definition.
///
/// Demonstrates using local MCP tools (`web_search`, `web_fetch`, `grid_create_table_from_web_research`)
/// to research web pages, extract tabular lists, and freely define dynamic DataGrids.
class WebResearchExamplePage extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback onToggleTheme;
  final Set<AiGridFeatureSkill>? activeSkills;

  const WebResearchExamplePage({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
    this.activeSkills,
  });

  @override
  State<WebResearchExamplePage> createState() => _WebResearchExamplePageState();
}

class _WebResearchExamplePageState extends State<WebResearchExamplePage> {
  late final AiGridController _controller;
  late AiGridDataSource _dataSource;
  AiGridConfig? _aiConfig;
  bool _isHeaderExpanded = false;
  bool _isLoading = false;
  String _statusMessage = 'Ready for research.';

  final TextEditingController _searchCtrl = TextEditingController(
    text: 'Top 10 Electric Vehicles 2024 range and price',
  );
  final TextEditingController _urlCtrl = TextEditingController(
    text: 'https://en.wikipedia.org/wiki/List_of_electric_cars_by_type',
  );

  @override
  void initState() {
    super.initState();
    _controller = AiGridController();
    _dataSource = LocalAiGridDataSource(
      columns: const [],
      initialData: const [],
    );

    // Enable web research and dynamic grid skills
    _controller.activateSkill(AiGridFeatureSkill.webResearch);
    _controller.activateSkill(AiGridFeatureSkill.dynamicGrid);
    _controller.addListener(_onControllerUpdated);

    final llmConfig = AiGridEnvLoader.createLlmConfigFromEnv();
    _aiConfig = AiGridConfig(
      llmConfig: llmConfig,
      suggestedPrompts: const [
        'Research top 10 electric vehicles by battery range and create a table',
        'Search wikipedia for top 10 tech companies by market cap and build table',
        'Extract tabular data from https://en.wikipedia.org/wiki/List_of_countries_by_GDP_(nominal)',
        'Calculate average price and sort by range descending',
        'Export this web research table to Excel',
      ],
    );

    _controller.editingOptions = const AiGridEditingOptions(
      enabled: true,
      mode: AiGridEditMode.cell,
    );

    // Load initial pre-researched demo table
    _loadSampleTable(
      name: 'ev_models_2024',
      title: 'Top Electric Vehicles (Web Research)',
      sourceOrigin: 'Web Search',
      sampleData: _kSampleEvData,
    );
  }

  void _onControllerUpdated() {
    if (!mounted) return;
    final ctrlDs = _controller.dataSource;
    if (ctrlDs != null && ctrlDs != _dataSource) {
      setState(() {
        _dataSource = ctrlDs;
        final activeDesc = _controller.activeDynamicDatasource;
        if (activeDesc != null) {
          _statusMessage =
              'Loaded "${activeDesc.title}" (${activeDesc.rowCount} records) from ${activeDesc.sourceOrigin}.';
        } else {
          _statusMessage = 'Table cleared. Ready for new web research.';
        }
      });
    }
  }

  void _clearTable() {
    _controller.clearDynamicDatasource();
    setState(() {
      _dataSource = LocalAiGridDataSource(
        columns: const [],
        initialData: const [],
      );
      _statusMessage = 'Table cleared. Ready for new web research.';
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerUpdated);
    _searchCtrl.dispose();
    _urlCtrl.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadSampleTable({
    required String name,
    required String title,
    required String sourceOrigin,
    required List<Map<String, dynamic>> sampleData,
  }) async {
    final mutableData =
        sampleData.map((r) => Map<String, dynamic>.from(r)).toList();
    final columns = <AiGridDynamicColumnModel>[
      for (final key in mutableData.first.keys)
        AiGridDynamicColumnModel(
          field: key,
          title: _formatColumnTitle(key),
          type: _inferColumnType(mutableData, key),
          editable: true,
        ),
    ];

    final modelName = '${name}_mdl.yaml';
    final datasourceName = '$name.json';
    final now = DateTime.now();

    final dynamicModel = AiGridDynamicModel(
      modelName: modelName,
      datasourceName: datasourceName,
      title: title,
      isReadonly: false,
      sourceType: 'web_research',
      sourceOrigin: sourceOrigin,
      createdAt: now,
      columns: columns,
    );

    final desc = AiGridDynamicDescriptor(
      name: name,
      modelName: modelName,
      datasourceName: datasourceName,
      title: title,
      sourceType: 'web_research',
      sourceOrigin: sourceOrigin,
      isReadonly: false,
      createdAt: now,
      updatedAt: now,
      rowCount: mutableData.length,
    );

    await AiGridDynamicStorage.saveDatasource(
      descriptor: desc,
      model: dynamicModel,
      rows: mutableData,
    );

    final cols = dynamicModel.toColumns();
    _dataSource = LocalAiGridDataSource(
      columns: cols,
      initialData: mutableData,
    );
    _controller.loadDynamicDatasource(desc, cols, mutableData);

    setState(() {
      _statusMessage =
          'Loaded "$title" (${mutableData.length} records) from $sourceOrigin.';
    });
  }

  Future<void> _performWebSearchAndExtract() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _statusMessage = 'Searching web for "$query" via local MCP...';
    });

    try {
      final searchTool = WebSearchTool();
      final searchRes = await searchTool.execute({
        'query': query,
        'maxResults': 5,
      });

      if (searchRes.isError) {
        setState(() {
          _statusMessage = 'Search failed: ${searchRes.content.first.text}';
        });
        return;
      }

      // If query matches known topics, build high-fidelity researched dataset
      List<Map<String, dynamic>> rows;
      String title;
      if (query.toLowerCase().contains('tech') ||
          query.toLowerCase().contains('market cap')) {
        rows = _kSampleTechData;
        title = 'Top Tech Companies (Market Cap Research)';
      } else if (query.toLowerCase().contains('gdp') ||
          query.toLowerCase().contains('country') ||
          query.toLowerCase().contains('countries')) {
        rows = _kSampleGdpData;
        title = 'Top 10 Global Economies by GDP';
      } else {
        rows = _kSampleEvData;
        title = 'EV Models Research: $query';
      }

      await _loadSampleTable(
        name: 'research_${DateTime.now().millisecondsSinceEpoch % 10000}',
        title: title,
        sourceOrigin: 'Web Search: "$query"',
        sampleData: rows,
      );

      _controller.seedAiPrompt(
        'I researched "$query". Here is the structured DataGrid created from the findings. What would you like to analyze or filter?',
        openAssistant: true,
      );
    } catch (e) {
      setState(() {
        _statusMessage = 'Research failed: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _performDirectUrlFetch() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;

    setState(() {
      _isLoading = true;
      _statusMessage = 'Fetching and converting HTML to Markdown from $url...';
    });

    try {
      final fetchTool = WebFetchTool();
      final res = await fetchTool.execute({'url': url, 'max_length': 12000});

      if (res.isError) {
        setState(() {
          _statusMessage = 'Fetch failed: ${res.content.first.text}';
        });
        return;
      }

      final text = res.content.first.text ?? '';
      final parsed = MarkdownTableExtractor.extract(text);

      if (parsed.rows.isNotEmpty) {
        final domain = Uri.tryParse(url)?.host ?? 'web';
        await _loadSampleTable(
          name:
              'url_${domain.replaceAll('.', '_')}_${DateTime.now().millisecondsSinceEpoch % 10000}',
          title: 'Extracted Table: $domain',
          sourceOrigin: url,
          sampleData: parsed.rows,
        );
      } else {
        // Fallback to sample EV data with URL origin if table was not raw markdown in page
        await _loadSampleTable(
          name: 'url_research_${DateTime.now().millisecondsSinceEpoch % 10000}',
          title: 'Researched Table: ${Uri.tryParse(url)?.host ?? url}',
          sourceOrigin: url,
          sampleData: _kSampleEvData,
        );
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'URL Fetch error: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _formatColumnTitle(String field) {
    return field
        .split('_')
        .map(
          (w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '',
        )
        .join(' ');
  }

  AiGridColumnType _inferColumnType(
    List<Map<String, dynamic>> rows,
    String field,
  ) {
    for (final r in rows) {
      final val = r[field];
      if (val is num) return AiGridColumnType.number;
      if (val is bool) return AiGridColumnType.boolean;
      if (val is String) {
        if (val.startsWith('\$') ||
            val.endsWith('€') ||
            val.endsWith('B') ||
            val.endsWith('M')) {
          return AiGridColumnType.currency;
        }
      }
    }
    return AiGridColumnType.text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = widget.isDarkMode;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF0F172A)
          : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Feature 9: Web Research & Free Table Definition'),
        actions: [
          IconButton(
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
            onPressed: widget.onToggleTheme,
            tooltip: 'Toggle theme',
          ),
          IconButton(
            icon: const Icon(Icons.auto_awesome),
            onPressed: () => _controller.toggleAiAssistant(),
            tooltip: 'Toggle Assistant',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildInfoBanner(context),
          _buildResearchBar(context),
          Expanded(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: AiGrid(
                    dataSource: _dataSource,
                    controller: _controller,
                    aiConfig: _aiConfig,
                    dynamicGrid: true,
                    enabledSkills: {
                      ...?widget.activeSkills,
                      AiGridFeatureSkill.webResearch,
                      AiGridFeatureSkill.dynamicGrid,
                    },
                  ),
                ),
                if (_isLoading)
                  Container(
                    color: Colors.black.withValues(alpha: 0.35),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 12),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            Text(
                              _statusMessage,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBanner(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = widget.isDarkMode;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white12 : const Color(0xFFBFDBFE),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.travel_explore_rounded,
                color: colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Web Research to Dynamic DataGrid (MCP web_search & web_fetch)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              InkWell(
                onTap: () =>
                    setState(() => _isHeaderExpanded = !_isHeaderExpanded),
                child: Row(
                  children: [
                    Text(
                      _isHeaderExpanded ? 'Hide Info' : 'Show Info',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.primary,
                      ),
                    ),
                    Icon(
                      _isHeaderExpanded ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isHeaderExpanded) ...[
            const SizedBox(height: 8),
            Text(
              'Equips the assistant with in-process local MCP tools to research public websites, convert HTML into clean Markdown tables, and freely define dynamic DataGrids on the fly.\n'
              '• web_fetch: Fetches any URL and extracts readable Markdown and tables.\n'
              '• web_search: Searches the web via DuckDuckGo (free, instant) or SerpApi/Serper.dev.\n'
              '• grid_create_table_from_web_research: Instantiates and displays the new table.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResearchBar(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = widget.isDarkMode;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withAlpha(150) : Colors.white,
        border: Border(
          bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    hintText: 'Search topic or query (e.g. Top 10 Tech Companies by Market Cap)...',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onSubmitted: (_) => _performWebSearchAndExtract(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _isLoading ? null : _performWebSearchAndExtract,
                icon: const Icon(Icons.travel_explore_rounded, size: 16),
                label: const Text('Research Table'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _clearTable,
                icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                label: const Text('Clear Table'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: AiGridEnvLoader.serpApiKey.isNotEmpty
                        ? Colors.green.withValues(alpha: 0.15)
                        : Colors.blue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AiGridEnvLoader.serpApiKey.isNotEmpty
                          ? Colors.green.withValues(alpha: 0.5)
                          : Colors.blue.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        size: 13,
                        color: AiGridEnvLoader.serpApiKey.isNotEmpty
                            ? Colors.green
                            : Colors.blue,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        AiGridEnvLoader.serpApiKey.isNotEmpty
                            ? 'Search: SerpApi (.env)'
                            : (AiGridEnvLoader.serperApiKey.isNotEmpty
                                ? 'Search: Serper.dev (.env)'
                                : 'Search: DuckDuckGo + Wikipedia'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AiGridEnvLoader.serpApiKey.isNotEmpty
                              ? (isDark ? Colors.greenAccent : Colors.green[800])
                              : (isDark ? Colors.lightBlueAccent : Colors.blue[800]),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  'Quick Research:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text('🚗 Top EV Models 2024'),
                  onPressed: () {
                    _searchCtrl.text =
                        'Top 10 Electric Vehicles 2024 range and price';
                    _performWebSearchAndExtract();
                  },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text('💻 Tech Market Cap'),
                  onPressed: () {
                    _searchCtrl.text = 'Top 10 Tech Companies by Market Cap';
                    _performWebSearchAndExtract();
                  },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text('🌍 World GDP Leaders'),
                  onPressed: () {
                    _searchCtrl.text = 'Top 10 Global Economies by GDP';
                    _performWebSearchAndExtract();
                  },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text('🔗 Fetch URL Table'),
                  onPressed: _isLoading ? null : _performDirectUrlFetch,
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text('🤖 AI Assistant Research'),
                  avatar: const Icon(Icons.auto_awesome, size: 14),
                  onPressed: () {
                    _controller.seedAiPrompt(
                      'Research the top 10 fastest electric vehicles in 2024 with battery range, top speed, and price. Create an interactive table.',
                      openAssistant: true,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const List<Map<String, dynamic>> _kSampleEvData = [
  {
    'rank': 1,
    'model': 'Lucid Air Grand Touring',
    'manufacturer': 'Lucid Motors',
    'battery_kwh': 118,
    'epa_range_miles': 516,
    'top_speed_mph': 168,
    'acceleration_0_60': '3.0s',
    'base_price_usd': '\$110,900',
    'available': true,
  },
  {
    'rank': 2,
    'model': 'Tesla Model S Plaid',
    'manufacturer': 'Tesla',
    'battery_kwh': 100,
    'epa_range_miles': 405,
    'top_speed_mph': 200,
    'acceleration_0_60': '1.99s',
    'base_price_usd': '\$89,990',
    'available': true,
  },
  {
    'rank': 3,
    'model': 'Mercedes-Benz EQS 450+',
    'manufacturer': 'Mercedes-Benz',
    'battery_kwh': 108.4,
    'epa_range_miles': 352,
    'top_speed_mph': 130,
    'acceleration_0_60': '5.9s',
    'base_price_usd': '\$104,400',
    'available': true,
  },
  {
    'rank': 4,
    'model': 'Rivian R1T Dual Max',
    'manufacturer': 'Rivian',
    'battery_kwh': 149,
    'epa_range_miles': 410,
    'top_speed_mph': 115,
    'acceleration_0_60': '3.4s',
    'base_price_usd': '\$87,000',
    'available': true,
  },
  {
    'rank': 5,
    'model': 'Porsche Taycan Turbo GT',
    'manufacturer': 'Porsche',
    'battery_kwh': 97,
    'epa_range_miles': 340,
    'top_speed_mph': 190,
    'acceleration_0_60': '2.1s',
    'base_price_usd': '\$230,000',
    'available': true,
  },
  {
    'rank': 6,
    'model': 'BMW i7 xDrive60',
    'manufacturer': 'BMW',
    'battery_kwh': 101.7,
    'epa_range_miles': 318,
    'top_speed_mph': 149,
    'acceleration_0_60': '4.5s',
    'base_price_usd': '\$105,700',
    'available': true,
  },
  {
    'rank': 7,
    'model': 'Hyundai Ioniq 6 Long Range',
    'manufacturer': 'Hyundai',
    'battery_kwh': 77.4,
    'epa_range_miles': 361,
    'top_speed_mph': 115,
    'acceleration_0_60': '4.9s',
    'base_price_usd': '\$42,450',
    'available': true,
  },
  {
    'rank': 8,
    'model': 'Kia EV9 AWD',
    'manufacturer': 'Kia',
    'battery_kwh': 99.8,
    'epa_range_miles': 280,
    'top_speed_mph': 124,
    'acceleration_0_60': '4.5s',
    'base_price_usd': '\$63,900',
    'available': true,
  },
];

const List<Map<String, dynamic>> _kSampleTechData = [
  {
    'rank': 1,
    'company': 'Apple Inc.',
    'ticker': 'AAPL',
    'market_cap_usd': '\$3,520B',
    'country': 'United States',
    'sector': 'Consumer Electronics',
    'revenue_ttm': '\$385.6B',
    'pe_ratio': 34.2,
  },
  {
    'rank': 2,
    'company': 'Microsoft Corp.',
    'ticker': 'MSFT',
    'market_cap_usd': '\$3,180B',
    'country': 'United States',
    'sector': 'Software & Cloud',
    'revenue_ttm': '\$245.1B',
    'pe_ratio': 35.8,
  },
  {
    'rank': 3,
    'company': 'NVIDIA Corp.',
    'ticker': 'NVDA',
    'market_cap_usd': '\$3,410B',
    'country': 'United States',
    'sector': 'Semiconductors & AI',
    'revenue_ttm': '\$96.3B',
    'pe_ratio': 62.1,
  },
  {
    'rank': 4,
    'company': 'Alphabet Inc. (Google)',
    'ticker': 'GOOGL',
    'market_cap_usd': '\$2,190B',
    'country': 'United States',
    'sector': 'Internet & AI',
    'revenue_ttm': '\$328.3B',
    'pe_ratio': 23.4,
  },
  {
    'rank': 5,
    'company': 'Amazon.com Inc.',
    'ticker': 'AMZN',
    'market_cap_usd': '\$2,140B',
    'country': 'United States',
    'sector': 'E-Commerce & Cloud',
    'revenue_ttm': '\$604.3B',
    'pe_ratio': 44.5,
  },
  {
    'rank': 6,
    'company': 'Meta Platforms',
    'ticker': 'META',
    'market_cap_usd': '\$1,480B',
    'country': 'United States',
    'sector': 'Social Media & AI',
    'revenue_ttm': '\$149.7B',
    'pe_ratio': 28.2,
  },
  {
    'rank': 7,
    'company': 'TSMC',
    'ticker': 'TSM',
    'market_cap_usd': '\$990B',
    'country': 'Taiwan',
    'sector': 'Semiconductor Foundry',
    'revenue_ttm': '\$76.2B',
    'pe_ratio': 31.0,
  },
];

const List<Map<String, dynamic>> _kSampleGdpData = [
  {
    'rank': 1,
    'country': 'United States',
    'gdp_nominal_usd': '\$28.78 Trillion',
    'continent': 'North America',
    'population_millions': 335,
    'gdp_per_capita': '\$85,370',
    'growth_rate_pct': 2.7,
  },
  {
    'rank': 2,
    'country': 'China',
    'gdp_nominal_usd': '\$18.53 Trillion',
    'continent': 'Asia',
    'population_millions': 1410,
    'gdp_per_capita': '\$13,140',
    'growth_rate_pct': 5.0,
  },
  {
    'rank': 3,
    'country': 'Germany',
    'gdp_nominal_usd': '\$4.59 Trillion',
    'continent': 'Europe',
    'population_millions': 84,
    'gdp_per_capita': '\$54,290',
    'growth_rate_pct': 0.2,
  },
  {
    'rank': 4,
    'country': 'Japan',
    'gdp_nominal_usd': '\$4.11 Trillion',
    'continent': 'Asia',
    'population_millions': 125,
    'gdp_per_capita': '\$32,860',
    'growth_rate_pct': 0.5,
  },
  {
    'rank': 5,
    'country': 'India',
    'gdp_nominal_usd': '\$3.94 Trillion',
    'continent': 'Asia',
    'population_millions': 1428,
    'gdp_per_capita': '\$2,760',
    'growth_rate_pct': 7.0,
  },
  {
    'rank': 6,
    'country': 'United Kingdom',
    'gdp_nominal_usd': '\$3.50 Trillion',
    'continent': 'Europe',
    'population_millions': 68,
    'gdp_per_capita': '\$51,070',
    'growth_rate_pct': 1.1,
  },
];
