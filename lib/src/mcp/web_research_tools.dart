import 'dart:convert';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import '../config/ai_grid_dynamic_storage.dart';
import '../controllers/ai_grid_controller.dart';
import '../data/markdown_table_extractor.dart';
import '../models/ai_grid_column.dart';
import '../models/ai_grid_dynamic_datasource.dart';
import 'servers/fetch_mcp_server.dart';
import 'servers/web_search_mcp_server.dart';

/// MCP Tool that fetches web page content directly from URLs as clean Markdown.
class WebFetchTool extends McpLocalTool {
  final FetchMcpServer _server;

  WebFetchTool([FetchMcpServer? server])
      : _server = server ?? FetchMcpServer();

  FetchMcpServer get server => _server;

  @override
  String get name => 'web_fetch';

  @override
  String get description =>
      'Fetches a URL from the internet and converts HTML content into clean, readable '
      'Markdown while preserving HTML tables as Markdown tables. Supports pagination via start_index and max_length.';

  @override
  Map<String, dynamic> get inputSchema => {
        'type': 'object',
        'properties': {
          'url': {
            'type': 'string',
            'description': 'The HTTP or HTTPS URL to fetch and convert to Markdown.',
          },
          'max_length': {
            'type': 'integer',
            'default': 6000,
            'description':
                'Maximum number of characters to return (default: 6000).',
          },
          'start_index': {
            'type': 'integer',
            'default': 0,
            'description':
                'Character index to resume reading if content was truncated (default: 0).',
          },
          'raw': {
            'type': 'boolean',
            'default': false,
            'description':
                'If true, returns raw response body without markdown conversion.',
          },
        },
        'required': ['url'],
      };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    try {
      final res = await _server.executeTool('web_fetch', arguments);
      if (res.containsKey('error') && res['error'] != null) {
        return MCPToolResult.error(res['error'].toString());
      }
      return MCPToolResult.text(res['text']?.toString() ?? jsonEncode(res));
    } catch (e) {
      return MCPToolResult.error('Failed to fetch web content: $e');
    }
  }
}

/// MCP Tool that searches the public web for rankings, comparisons, articles, and data tables.
class WebSearchTool extends McpLocalTool {
  final WebSearchMcpServer _server;

  WebSearchTool([WebSearchMcpServer? server])
      : _server = server ?? WebSearchMcpServer();

  WebSearchMcpServer get server => _server;

  @override
  String get name => 'web_search';

  @override
  String get description =>
      'Searches the public web for real-time data, news, statistics, comparisons, and tabular information. '
      'Uses DuckDuckGo by default (zero configuration/API key required), or SerpApi / Serper.dev when configured.';

  @override
  Map<String, dynamic> get inputSchema => {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description': 'The search query string (e.g. "top 10 electric vehicles 2024 range and price").',
          },
          'maxResults': {
            'type': 'integer',
            'default': 5,
            'description': 'Maximum number of results to return (1-20).',
          },
          'provider': {
            'type': 'string',
            'enum': ['auto', 'duckduckgo', 'serpapi', 'serper', 'custom'],
            'description': 'Optional search provider override.',
          },
          'apiKey': {
            'type': 'string',
            'description': 'Optional API key for SerpApi or Serper.dev.',
          },
        },
        'required': ['query'],
      };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    try {
      final res = await _server.executeTool('web_search', arguments);
      if (res.containsKey('error') && res['error'] != null) {
        return MCPToolResult.error(res['error'].toString());
      }
      final results = res['results'] as List<dynamic>? ?? const [];
      final query = res['query'] ?? arguments['query'] ?? '';
      final provider = res['providerUsed'] ?? 'duckduckgo';

      final sb = StringBuffer();
      sb.writeln('Web Search Results for "$query" ($provider, ${results.length} found):');
      sb.writeln();
      for (var i = 0; i < results.length; i++) {
        final item = results[i] as Map<String, dynamic>;
        final title = item['title'] ?? 'Result ${i + 1}';
        final url = item['url'] ?? '';
        final snippet = item['snippet'] ?? '';
        sb.writeln('${i + 1}. **$title**');
        if (url.toString().isNotEmpty) {
          sb.writeln('   URL: $url');
        }
        if (snippet.toString().isNotEmpty) {
          sb.writeln('   Snippet: $snippet');
        }
        sb.writeln();
      }

      return MCPToolResult.text(sb.toString().trim());
    } catch (e) {
      return MCPToolResult.error('Web search failed: $e');
    }
  }
}

/// MCP Tool that allows the assistant to create, persist, and activate a dynamic DataGrid
/// directly from web research (e.g. extracted Markdown table, URL, or structured rows).
class GridCreateTableFromResearchTool extends McpLocalTool {
  final AiGridController controller;
  final FetchMcpServer _fetchServer;

  GridCreateTableFromResearchTool(
    this.controller, {
    FetchMcpServer? fetchServer,
  }) : _fetchServer = fetchServer ?? FetchMcpServer();

  @override
  String get name => 'grid_create_table_from_web_research';

  @override
  String get description =>
      'Instantiates a dynamic, interactive DataGrid from web research. Accepts either an extracted '
      'Markdown table string, direct structured rows & columns, or a URL to automatically fetch, extract, and display.';

  @override
  Map<String, dynamic> get inputSchema => {
        'type': 'object',
        'properties': {
          'name': {
            'type': 'string',
            'description': 'Unique identifier for the dynamic table (e.g. "ev_models_2024", "tech_market_cap").',
          },
          'title': {
            'type': 'string',
            'description': 'Human-readable title for the DataGrid.',
          },
          'markdown_table': {
            'type': 'string',
            'description': 'Optional Markdown table (| Header | ... |) containing the extracted research data.',
          },
          'url': {
            'type': 'string',
            'description': 'Optional URL from which to extract the table if markdown_table is not provided.',
          },
          'columns': {
            'type': 'array',
            'description': 'Optional explicit column model definitions.',
            'items': {'type': 'object'},
          },
          'data': {
            'type': 'array',
            'description': 'Optional direct array of row JSON objects.',
            'items': {'type': 'object'},
          },
          'source_origin': {
            'type': 'string',
            'description': 'URL or research query origin for documentation.',
          },
        },
        'required': ['name', 'title'],
      };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final rawName = arguments['name']?.toString().trim() ?? '';
    if (rawName.isEmpty) {
      return MCPToolResult.error('Parameter "name" is required.');
    }
    final name = rawName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final title = arguments['title']?.toString() ?? name;
    final sourceOrigin = arguments['source_origin']?.toString() ??
        arguments['url']?.toString() ??
        'Web Research';

    List<AiGridDynamicColumnModel> columns = [];
    List<Map<String, dynamic>> rows = [];

    // Case 1: Provided markdown table string
    final mdTable = arguments['markdown_table']?.toString().trim() ?? '';
    if (mdTable.isNotEmpty) {
      final res = MarkdownTableExtractor.extract(mdTable);
      if (res.rows.isNotEmpty) {
        rows = res.rows;
        columns = res.columns
            .map(
              (c) => AiGridDynamicColumnModel(
                field: c.field,
                title: c.title,
                type: c.type,
                editable: true,
              ),
            )
            .toList();
      }
    }

    // Case 2: Direct data array & columns provided
    if (rows.isEmpty && arguments['data'] is List) {
      final dataList = arguments['data'] as List;
      rows = dataList.map((r) => Map<String, dynamic>.from(r as Map)).toList();

      if (arguments['columns'] is List) {
        columns = (arguments['columns'] as List)
            .map(
              (c) => AiGridDynamicColumnModel.fromJson(
                Map<String, dynamic>.from(c as Map),
              ),
            )
            .toList();
      } else if (rows.isNotEmpty) {
        for (final k in rows.first.keys) {
          columns.add(
            AiGridDynamicColumnModel(
              field: k,
              title: k,
              type: AiGridColumnType.text,
              editable: true,
            ),
          );
        }
      }
    }

    // Case 3: URL provided — fetch web page and extract table
    if (rows.isEmpty && arguments['url'] != null) {
      final fetchRes = await _fetchServer.executeTool('web_fetch', {
        'url': arguments['url'],
        'max_length': 12000,
      });

      final text = fetchRes['contents']?.toString() ?? fetchRes['text']?.toString() ?? '';
      if (text.isNotEmpty) {
        final res = MarkdownTableExtractor.extract(text);
        if (res.rows.isNotEmpty) {
          rows = res.rows;
          columns = res.columns
              .map(
                (c) => AiGridDynamicColumnModel(
                  field: c.field,
                  title: c.title,
                  type: c.type,
                  editable: true,
                ),
              )
              .toList();
        }
      }
    }

    if (rows.isEmpty) {
      return MCPToolResult.error(
        'Could not construct table. Provide either "markdown_table", a valid "url" containing a table, or "data" rows.',
      );
    }

    // Persist and activate the new dynamic DataGrid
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

    final descriptor = AiGridDynamicDescriptor(
      name: name,
      modelName: modelName,
      datasourceName: datasourceName,
      title: title,
      sourceType: 'web_research',
      sourceOrigin: sourceOrigin,
      isReadonly: false,
      createdAt: now,
      updatedAt: now,
      rowCount: rows.length,
    );

    await AiGridDynamicStorage.saveDatasource(
      descriptor: descriptor,
      model: dynamicModel,
      rows: rows,
    );

    controller.loadDynamicDatasource(
      descriptor,
      dynamicModel.toColumns(),
      rows,
    );

    return MCPToolResult.text(
      'Successfully created dynamic DataGrid "$title" with ${rows.length} rows and ${columns.length} columns '
      'from web research ($sourceOrigin). The table is now active, editable, and ready in the DataGrid.',
    );
  }
}
