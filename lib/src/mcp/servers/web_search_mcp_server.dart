import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../config/ai_grid_config.dart';
import '../internal_mcp_server.dart';

/// Pure Dart implementation of the Model Context Protocol (MCP) Web Search Server.
///
/// Supports:
/// 1) DuckDuckGo (free, instant, zero configuration/API key required)
/// 2) SerpApi (Google Search via https://serpapi.com when API key configured)
/// 3) Serper.dev (Google Search via https://google.serper.dev when API key configured)
/// 4) Custom REST search endpoint
class WebSearchMcpServer extends InternalMcpServer {
  String _providerPreference = 'auto';
  int _defaultMaxResults = 5;
  String _apiKey = '';
  String _customEndpoint = '';

  @override
  String get type => 'web_search';

  @override
  String get displayName => 'Web Search';

  @override
  String get description =>
      'Searches the public web for current data, statistics, comparisons, and tabular information. '
      'Uses DuckDuckGo by default (zero configuration), or SerpApi / Serper.dev when configured.';

  @override
  String get iconName => 'search';

  @override
  Map<String, dynamic> get initParamSchema => const {
        'type': 'object',
        'properties': {
          'provider': {
            'type': 'string',
            'enum': ['auto', 'duckduckgo', 'serpapi', 'serper', 'custom'],
            'default': 'auto',
            'description': 'Preferred search provider.',
          },
          'apiKey': {
            'type': 'string',
            'description': 'Optional API key for SerpApi or Serper.dev.',
          },
          'customEndpoint': {
            'type': 'string',
            'description': 'Optional custom search API endpoint URL.',
          },
          'maxResults': {
            'type': 'integer',
            'default': 5,
            'description': 'Default max results (1-20).',
          },
        },
      };

  @override
  Map<String, dynamic> get defaultInitParams => const {
        'provider': 'auto',
        'maxResults': 5,
      };

  @override
  String get defaultSystemPrompt =>
      'You have access to the web_search tool. Use it whenever the user asks for up-to-date '
      'information, data tables, prices, specifications, rankings, or comparisons from the web. '
      'After finding URLs, use web_fetch to read the detailed content and extract structured data.';

  @override
  Future<void> initialize(Map<String, dynamic> initParams) async {
    _providerPreference =
        (initParams['provider'] as String? ?? 'auto').trim().toLowerCase();
    _apiKey = (initParams['apiKey'] as String? ?? '').trim();
    _customEndpoint = (initParams['customEndpoint'] as String? ?? '').trim();
    _defaultMaxResults =
        ((initParams['maxResults'] as int?) ?? 5).clamp(1, 20);
  }

  @override
  List<McpToolDescriptor> get tools => [
        const McpToolDescriptor(
          name: 'web_search',
          description:
              'Searches the public web for any query (rankings, prices, statistics, tables). '
              'Returns titles, URLs, and snippets. Works out of the box with DuckDuckGo.',
          inputSchema: {
            'type': 'object',
            'properties': {
              'query': {
                'type': 'string',
                'description': 'Search query string.',
              },
              'maxResults': {
                'type': 'integer',
                'description':
                    'Maximum number of results to return (default: 5, max: 20).',
              },
              'provider': {
                'type': 'string',
                'enum': ['auto', 'duckduckgo', 'serpapi', 'serper', 'custom'],
                'description': 'Optional per-call search provider override.',
              },
              'apiKey': {
                'type': 'string',
                'description': 'Optional API key for SerpApi or Serper.dev.',
              },
            },
            'required': ['query'],
          },
        ),
      ];

  @override
  Future<Map<String, dynamic>> executeTool(
    String toolName,
    Map<String, dynamic> arguments,
  ) async {
    switch (toolName) {
      case 'web_search':
        return _webSearch(arguments);
      default:
        return {'error': 'Unknown tool: $toolName'};
    }
  }

  Future<Map<String, dynamic>> _webSearch(Map<String, dynamic> args) async {
    final query = (args['query'] as String?)?.trim();
    if (query == null || query.isEmpty) {
      return {'error': 'Parameter "query" is required.'};
    }

    final maxResults =
        ((args['maxResults'] as int?) ?? _defaultMaxResults).clamp(1, 20);
    final providerOverride =
        (args['provider'] as String?)?.trim().toLowerCase();
    var provider = (providerOverride != null && providerOverride.isNotEmpty)
        ? providerOverride
        : _providerPreference;

    final envSerpKey = AiGridEnvLoader.serpApiKey;
    final envSerperKey = AiGridEnvLoader.serperApiKey;
    final envProvider = AiGridEnvLoader.webSearchProvider;

    var apiKey =
        ((args['apiKey'] as String?)?.trim().isNotEmpty ?? false)
            ? (args['apiKey'] as String).trim()
            : _apiKey;

    if (apiKey.isEmpty) {
      if (provider == 'serpapi' && envSerpKey.isNotEmpty) {
        apiKey = envSerpKey;
      } else if (provider == 'serper' && envSerperKey.isNotEmpty) {
        apiKey = envSerperKey;
      } else if (provider == 'auto') {
        if (envSerpKey.isNotEmpty) {
          apiKey = envSerpKey;
          provider = 'serpapi';
        } else if (envSerperKey.isNotEmpty) {
          apiKey = envSerperKey;
          provider = 'serper';
        } else if (envProvider != 'duckduckgo' && envProvider != 'auto') {
          provider = envProvider;
        }
      }
    }

    if (provider == 'serpapi' ||
        (provider == 'auto' && apiKey.isNotEmpty && _providerPreference == 'serpapi')) {
      final res = await _searchSerpApi(query, maxResults, apiKey);
      if (res['error'] == null &&
          (res['results'] as List?)?.isNotEmpty == true) {
        return res;
      }
      if (providerOverride == 'serpapi') return res;
    }

    if (provider == 'serper' ||
        (provider == 'auto' && apiKey.isNotEmpty && _providerPreference == 'serper')) {
      final res = await _searchSerper(query, maxResults, apiKey);
      if (res['error'] == null &&
          (res['results'] as List?)?.isNotEmpty == true) {
        return res;
      }
      if (providerOverride == 'serper') return res;
    }

    if (provider == 'custom' && _customEndpoint.isNotEmpty) {
      final res = await _searchCustom(query, maxResults);
      if (res['error'] == null) return res;
    }

    // Default universal fallback: DuckDuckGo + Wikipedia OpenSearch (zero configuration required)
    return _searchDuckDuckGo(query, maxResults);
  }

  Future<Map<String, dynamic>> _searchDuckDuckGo(
    String query,
    int maxResults,
  ) async {
    final uri = Uri.parse(
      'https://api.duckduckgo.com/',
    ).replace(
      queryParameters: {
        'q': query,
        'format': 'json',
        'no_html': '1',
        'skip_disambig': '1',
      },
    );

    try {
      final response = await http
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'Mozilla/5.0 (compatible; AiGrid-Search/1.0)',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return {
          'error':
              'DuckDuckGo search error ${response.statusCode}: ${response.reasonPhrase}',
        };
      }

      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final results = <Map<String, dynamic>>[];

      final heading = (data['Heading'] ?? '').toString();
      final abstract = (data['AbstractText'] ?? '').toString();
      final abstractUrl = (data['AbstractURL'] ?? '').toString();
      if (heading.isNotEmpty || abstract.isNotEmpty) {
        results.add({
          'title': heading.isNotEmpty ? heading : query,
          'url': abstractUrl,
          'snippet': abstract,
        });
      }

      final relatedTopics =
          data['RelatedTopics'] as List<dynamic>? ?? const [];
      for (final topic in relatedTopics) {
        if (results.length >= maxResults) break;

        if (topic is Map<String, dynamic>) {
          if (topic.containsKey('Topics')) {
            final nested = topic['Topics'] as List<dynamic>? ?? const [];
            for (final nestedTopic
                in nested.whereType<Map<String, dynamic>>()) {
              if (results.length >= maxResults) break;
              final text = (nestedTopic['Text'] ?? '').toString();
              final url = (nestedTopic['FirstURL'] ?? '').toString();
              if (text.isNotEmpty || url.isNotEmpty) {
                results.add({
                  'title': text.split(' - ').first.trim(),
                  'url': url,
                  'snippet': text,
                });
              }
            }
          } else {
            final text = (topic['Text'] ?? '').toString();
            final url = (topic['FirstURL'] ?? '').toString();
            if (text.isNotEmpty || url.isNotEmpty) {
              results.add({
                'title': text.split(' - ').first.trim(),
                'url': url,
                'snippet': text,
              });
            }
          }
        }
      }

      // If instant answer was empty, try html scraper fallback for web search
      if (results.isEmpty) {
        final htmlFallback = await _searchDuckDuckGoHtml(query, maxResults);
        if (htmlFallback.isNotEmpty) {
          return {
            'providerUsed': 'duckduckgo_web',
            'query': query,
            'returned': htmlFallback.length,
            'results': htmlFallback,
          };
        }
      }

      // If still empty, fallback to Wikipedia public search API (CORS-safe & rich tabular articles)
      if (results.isEmpty) {
        final wikiFallback = await _searchWikipedia(query, maxResults);
        if (wikiFallback.isNotEmpty) {
          return {
            'providerUsed': 'wikipedia_search',
            'query': query,
            'returned': wikiFallback.length,
            'results': wikiFallback,
          };
        }
      }

      return {
        'providerUsed': 'duckduckgo',
        'query': query,
        'returned': results.length,
        'results': results,
      };
    } catch (e) {
      debugPrint('[WebSearch] DuckDuckGo failed: $e');
      final wikiFallback = await _searchWikipedia(query, maxResults);
      if (wikiFallback.isNotEmpty) {
        return {
          'providerUsed': 'wikipedia_search',
          'query': query,
          'returned': wikiFallback.length,
          'results': wikiFallback,
        };
      }
      return {'error': 'DuckDuckGo web search failed: $e', 'results': const []};
    }
  }

  Future<List<Map<String, dynamic>>> _searchWikipedia(
    String query,
    int maxResults,
  ) async {
    try {
      final cleanQuery = query
          .replaceAll(RegExp(r'site:\S+', caseSensitive: false), '')
          .replaceAll('"', '')
          .trim();
      if (cleanQuery.isEmpty) return const [];

      final uri = Uri.parse('https://en.wikipedia.org/w/api.php').replace(
        queryParameters: {
          'action': 'query',
          'list': 'search',
          'srsearch': cleanQuery,
          'srlimit': '$maxResults',
          'format': 'json',
          'origin': '*',
        },
      );
      final resp = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return const [];

      final data =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final queryObj = data['query'] as Map<String, dynamic>?;
      final searchList = queryObj?['search'] as List<dynamic>? ?? const [];

      final results = <Map<String, dynamic>>[];
      for (final item in searchList.whereType<Map<String, dynamic>>()) {
        if (results.length >= maxResults) break;
        final title = (item['title'] ?? '').toString().trim();
        final snippet = _cleanHtml((item['snippet'] ?? '').toString());
        if (title.isNotEmpty) {
          final slug = Uri.encodeComponent(title.replaceAll(' ', '_'));
          results.add({
            'title': '$title - Wikipedia',
            'url': 'https://en.wikipedia.org/wiki/$slug',
            'snippet': snippet,
          });
        }
      }
      return results;
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _searchDuckDuckGoHtml(
    String query,
    int maxResults,
  ) async {
    try {
      final uri = Uri.parse('https://html.duckduckgo.com/html/').replace(
        queryParameters: {'q': query},
      );
      final resp = await http.post(
        uri,
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          'Accept': 'text/html',
        },
      ).timeout(const Duration(seconds: 10));

      if (resp.statusCode != 200) return const [];

      final results = <Map<String, dynamic>>[];
      final titleAndHrefRegex = RegExp(
        r'<a[^>]+class="result__a"[^>]+href="([^"]*)"[^>]*>(.*?)</a>',
        caseSensitive: false,
      );
      final snippetRegex = RegExp(
        r'<a[^>]+class="result__snippet"[^>]*>(.*?)</a>',
        caseSensitive: false,
      );

      final titleMatches = titleAndHrefRegex.allMatches(resp.body).toList();
      final snippets = snippetRegex
          .allMatches(resp.body)
          .map((m) => _cleanHtml(m.group(1) ?? ''))
          .toList();

      for (var i = 0;
          i < titleMatches.length && results.length < maxResults;
          i++) {
        var rawUrl = _cleanHtml(titleMatches[i].group(1) ?? '').trim();
        final title = _cleanHtml(titleMatches[i].group(2) ?? '').trim();

        if (rawUrl.contains('uddg=')) {
          final uddgPart = rawUrl.split('uddg=').last.split('&').first;
          rawUrl = Uri.decodeComponent(uddgPart);
        } else if (rawUrl.startsWith('//')) {
          rawUrl = 'https:$rawUrl';
        } else if (rawUrl.isNotEmpty && !rawUrl.startsWith('http')) {
          rawUrl = 'https://$rawUrl';
        }

        if (rawUrl == 'https://' || rawUrl.isEmpty) continue;

        results.add({
          'title': title,
          'url': rawUrl,
          'snippet': i < snippets.length ? snippets[i] : '',
        });
      }
      return results;
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, dynamic>> _searchSerpApi(
    String query,
    int maxResults,
    String apiKey,
  ) async {
    final uri = Uri.parse('https://serpapi.com/search').replace(
      queryParameters: {
        'engine': 'google',
        'q': query,
        'num': '$maxResults',
        'api_key': apiKey,
      },
    );

    try {
      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return {
          'error':
              'SerpApi error ${response.statusCode}: ${data["error"] ?? response.reasonPhrase}',
        };
      }

      final items = (data['organic_results'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .take(maxResults)
          .map(
            (item) => {
              'title': item['title']?.toString() ?? '',
              'url': item['link']?.toString() ?? '',
              'snippet': item['snippet']?.toString() ?? '',
            },
          )
          .toList();

      return {
        'providerUsed': 'serpapi',
        'query': query,
        'returned': items.length,
        'results': items,
      };
    } catch (e) {
      return {'error': 'SerpApi search failed: $e'};
    }
  }

  Future<Map<String, dynamic>> _searchSerper(
    String query,
    int maxResults,
    String apiKey,
  ) async {
    final uri = Uri.parse('https://google.serper.dev/search');
    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'X-API-KEY': apiKey,
            },
            body: jsonEncode({'q': query, 'num': maxResults}),
          )
          .timeout(const Duration(seconds: 15));

      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return {
          'error':
              'Serper error ${response.statusCode}: ${data["message"] ?? response.reasonPhrase}',
        };
      }

      final items = (data['organic'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .take(maxResults)
          .map(
            (item) => {
              'title': item['title']?.toString() ?? '',
              'url': item['link']?.toString() ?? '',
              'snippet': item['snippet']?.toString() ?? '',
            },
          )
          .toList();

      return {
        'providerUsed': 'serper',
        'query': query,
        'returned': items.length,
        'results': items,
      };
    } catch (e) {
      return {'error': 'Serper.dev search failed: $e'};
    }
  }

  Future<Map<String, dynamic>> _searchCustom(
    String query,
    int maxResults,
  ) async {
    try {
      final uri = Uri.parse(_customEndpoint).replace(
        queryParameters: {'q': query, 'limit': '$maxResults'},
      );
      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return {
        'providerUsed': 'custom',
        'query': query,
        'results': data is List ? data : [data],
      };
    } catch (e) {
      return {'error': 'Custom search failed: $e'};
    }
  }

  String _cleanHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
  }
}

