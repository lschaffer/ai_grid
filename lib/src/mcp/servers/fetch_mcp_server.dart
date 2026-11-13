import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../internal_mcp_server.dart';

/// Pure Dart implementation of the Model Context Protocol (MCP) Fetch Server.
///
/// Compatible with the official `@modelcontextprotocol/server-fetch`:
/// Fetches a URL from the internet and converts HTML content into clean, readable
/// Markdown (including preservation of HTML tables as Markdown tables) with pagination
/// support via [start_index] and [max_length].
class FetchMcpServer extends InternalMcpServer {
  int _defaultMaxLength = 6000;
  String _customUserAgent = '';

  @override
  String get type => 'fetch';

  @override
  String get displayName => 'Web Page Fetcher';

  @override
  String get description =>
      'Fetches web pages from the internet and converts HTML content into '
      'clean Markdown with pagination support and table extraction.';

  @override
  String get iconName => 'language';

  @override
  Map<String, dynamic> get initParamSchema => const {
        'type': 'object',
        'properties': {
          'defaultMaxLength': {
            'type': 'integer',
            'default': 6000,
            'description':
                'Default maximum characters to return per fetch request.',
          },
          'userAgent': {
            'type': 'string',
            'description': 'Optional custom User-Agent header.',
          },
        },
      };

  @override
  Map<String, dynamic> get defaultInitParams => const {
        'defaultMaxLength': 6000,
      };

  @override
  String get defaultSystemPrompt =>
      'You have access to the web_fetch tool to retrieve web page content directly from URLs as clean Markdown. '
      'Use web_fetch to read articles, Wikipedia pages, financial data, product tables, or specifications discovered '
      'via web_search or requested by the user. If content is truncated, pass start_index to continue reading. '
      'When you encounter tabular data, extract the rows and columns to create dynamic DataGrids.';

  @override
  Future<void> initialize(Map<String, dynamic> initParams) async {
    _defaultMaxLength =
        ((initParams['defaultMaxLength'] as int?) ?? 6000).clamp(100, 100000);
    _customUserAgent = (initParams['userAgent'] as String? ?? '').trim();
  }

  @override
  List<McpToolDescriptor> get tools => [
        const McpToolDescriptor(
          name: 'web_fetch',
          description:
              'Fetches a URL from the internet and extracts its contents as markdown (or raw text). '
              'Preserves tables as markdown tables. Supports pagination via start_index and max_length.',
          inputSchema: {
            'type': 'object',
            'properties': {
              'url': {
                'type': 'string',
                'description': 'The HTTP or HTTPS URL to fetch.',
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
                    'On return, start at this character index (default: 0).',
              },
              'raw': {
                'type': 'boolean',
                'default': false,
                'description':
                    'If true, returns raw response body without markdown conversion.',
              },
            },
            'required': ['url'],
          },
        ),
      ];

  @override
  Future<Map<String, dynamic>> executeTool(
    String toolName,
    Map<String, dynamic> arguments,
  ) async {
    switch (toolName) {
      case 'web_fetch':
      case 'fetch':
        return _fetchUrl(arguments);
      default:
        return {'error': 'Unknown tool: $toolName'};
    }
  }

  Future<Map<String, dynamic>> _fetchUrl(Map<String, dynamic> args) async {
    final rawUrl = (args['url'] as String?)?.trim();
    if (rawUrl == null || rawUrl.isEmpty) {
      return {'error': 'Parameter "url" is required.'};
    }

    final parsedUri = Uri.tryParse(rawUrl);
    if (parsedUri == null ||
        (parsedUri.scheme != 'http' && parsedUri.scheme != 'https')) {
      return {
        'error':
            'Invalid URL: "$rawUrl". URL must start with http:// or https://.',
      };
    }

    final path = parsedUri.path.toLowerCase();
    final dotIdx = path.lastIndexOf('.');
    if (dotIdx != -1 && dotIdx < path.length - 1) {
      final ext = path.substring(dotIdx + 1).split('?').first;
      if (_kBinaryExtensions.contains(ext)) {
        return {
          'error':
              'URL points to a binary file extension (.$ext). '
              'The fetch tool is intended for HTML, Markdown, JSON, and text documents.',
        };
      }
    }

    final rawMode = args['raw'] == true;
    final startIndex = (args['start_index'] as int? ?? 0);
    final maxLength = (args['max_length'] as int? ?? _defaultMaxLength)
        .clamp(100, 100000);

    try {
      final userAgent = _customUserAgent.isNotEmpty
          ? _customUserAgent
          : 'Mozilla/5.0 (compatible; AiGrid-WebFetch/1.0; ModelContextProtocol/1.0)';

      final response = await http
          .get(
            parsedUri,
            headers: {
              'Accept':
                  'text/html,application/xhtml+xml,application/xml;q=0.9,text/plain;q=0.8,text/markdown;q=0.7,application/json;q=0.9,*/*;q=0.5',
              'Accept-Language': 'en-US,en;q=0.9',
              'User-Agent': userAgent,
            },
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return {
          'error':
              'HTTP request failed with status code ${response.statusCode}: ${response.reasonPhrase ?? "Unknown"}',
          'status': response.statusCode,
          'url': rawUrl,
        };
      }

      final contentType =
          (response.headers['content-type'] ?? '').toLowerCase();

      if (_isBinaryContentType(contentType)) {
        return {
          'error':
              'Unsupported content-type: "$contentType". The fetch tool is intended for text, HTML, and Markdown.',
          'content_type': contentType,
          'url': rawUrl,
        };
      }

      final body = utf8.decode(response.bodyBytes, allowMalformed: true);

      String content;
      final isHtml = contentType.contains('text/html') ||
          contentType.contains('application/xhtml+xml') ||
          body.trimLeft().startsWith('<!DOCTYPE') ||
          body.trimLeft().startsWith('<html');

      if (rawMode || (!isHtml && !contentType.contains('xml'))) {
        content = body;
      } else {
        content = _htmlToMarkdown(body, parsedUri);
      }

      final totalLength = content.length;
      final clampedStart = startIndex.clamp(0, totalLength);
      final clampedEnd =
          (clampedStart + maxLength).clamp(clampedStart, totalLength);
      final slice = content.substring(clampedStart, clampedEnd);
      final hasMore = clampedEnd < totalLength;

      final formattedText = StringBuffer();
      formattedText.writeln('Contents of $rawUrl:');
      formattedText.writeln();
      formattedText.write(slice);
      if (hasMore) {
        formattedText.writeln();
        formattedText.writeln();
        formattedText.write(
          '[Content truncated. Showing characters $clampedStart to $clampedEnd of $totalLength. '
          'Call web_fetch with start_index: $clampedEnd to continue reading.]',
        );
      }

      return {
        'url': rawUrl,
        'status': response.statusCode,
        'contents': slice,
        'text': formattedText.toString(),
        'start_index': clampedStart,
        'end_index': clampedEnd,
        'total_length': totalLength,
        'has_more': hasMore,
        if (hasMore) 'next_start_index': clampedEnd,
      };
    } catch (e) {
      debugPrint('[Fetch MCP] Failed to fetch $rawUrl: $e');
      return {'error': 'Failed to fetch $rawUrl: $e', 'url': rawUrl};
    }
  }

  bool _isBinaryContentType(String contentType) {
    if (contentType.isEmpty) return false;
    final ct = contentType.toLowerCase();
    return ct.startsWith('image/') ||
        ct.startsWith('audio/') ||
        ct.startsWith('video/') ||
        ct.contains('application/octet-stream') ||
        ct.contains('application/pdf') ||
        ct.contains('application/zip') ||
        ct.contains('application/gzip') ||
        ct.contains('application/x-tar') ||
        ct.contains('application/x-executable') ||
        ct.contains('application/x-msdownload') ||
        ct.contains('application/vnd.android.package-archive');
  }

  /// Converts HTML to clean, readable Markdown while preserving tables as Markdown tables.
  String _htmlToMarkdown(String html, Uri baseUrl) {
    var text = html;

    // Extract title
    String title = '';
    final titleMatch = RegExp(
      r'<title[^>]*>(.*?)</title>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(text);
    if (titleMatch != null) {
      title = _stripTags(titleMatch.group(1) ?? '').trim();
    }

    // Strip scripts, styles, noscript, svg, canvas, head, comments
    text = text.replaceAll(
      RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false, dotAll: true),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<style[^>]*>.*?</style>', caseSensitive: false, dotAll: true),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<noscript[^>]*>.*?</noscript>', caseSensitive: false, dotAll: true),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<svg[^>]*>.*?</svg>', caseSensitive: false, dotAll: true),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<canvas[^>]*>.*?</canvas>', caseSensitive: false, dotAll: true),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'<!--.*?-->', caseSensitive: false, dotAll: true),
      ' ',
    );

    // Convert HTML tables into Markdown tables before stripping tags
    text = _convertHtmlTablesToMarkdown(text);

    // Code blocks <pre><code>...</code></pre> and <pre>...</pre>
    text = text.replaceAllMapped(
      RegExp(
        r'<pre[^>]*><code[^>]*>(.*?)</code></pre>',
        caseSensitive: false,
        dotAll: true,
      ),
      (m) => '\n\n```\n${_stripTags(m.group(1) ?? '').trim()}\n```\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'<pre[^>]*>(.*?)</pre>', caseSensitive: false, dotAll: true),
      (m) => '\n\n```\n${_stripTags(m.group(1) ?? '').trim()}\n```\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'<code[^>]*>(.*?)</code>', caseSensitive: false, dotAll: true),
      (m) => '`${_stripTags(m.group(1) ?? '').trim()}`',
    );

    // Headings
    text = text.replaceAllMapped(
      RegExp(r'<h1[^>]*>(.*?)</h1>', caseSensitive: false, dotAll: true),
      (m) => '\n\n# ${_stripTags(m.group(1) ?? '').trim()}\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'<h2[^>]*>(.*?)</h2>', caseSensitive: false, dotAll: true),
      (m) => '\n\n## ${_stripTags(m.group(1) ?? '').trim()}\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'<h3[^>]*>(.*?)</h3>', caseSensitive: false, dotAll: true),
      (m) => '\n\n### ${_stripTags(m.group(1) ?? '').trim()}\n\n',
    );
    text = text.replaceAllMapped(
      RegExp(r'<h[4-6][^>]*>(.*?)</h[4-6]>', caseSensitive: false, dotAll: true),
      (m) => '\n\n#### ${_stripTags(m.group(1) ?? '').trim()}\n\n',
    );

    // Links: convert <a href="...">text</a> to [text](url)
    text = text.replaceAllMapped(
      RegExp(r'<a\s+[^>]*href="([^"]+)"[^>]*>(.*?)</a>', caseSensitive: false, dotAll: true),
      (m) {
        final href = (m.group(1) ?? '').trim();
        final linkText = _stripTags(m.group(2) ?? '').trim();
        if (href.isEmpty || href.startsWith('javascript:')) return linkText;
        if (linkText.isEmpty) return '';
        try {
          final uri = Uri.parse(href);
          final resolved = uri.hasScheme ? uri : baseUrl.resolveUri(uri);
          return '[$linkText]($resolved)';
        } catch (_) {
          return '[$linkText]($href)';
        }
      },
    );
    text = text.replaceAllMapped(
      RegExp(r"<a\s+[^>]*href='([^']+)'[^>]*>(.*?)</a>", caseSensitive: false, dotAll: true),
      (m) {
        final href = (m.group(1) ?? '').trim();
        final linkText = _stripTags(m.group(2) ?? '').trim();
        if (href.isEmpty || href.startsWith('javascript:')) return linkText;
        if (linkText.isEmpty) return '';
        try {
          final uri = Uri.parse(href);
          final resolved = uri.hasScheme ? uri : baseUrl.resolveUri(uri);
          return '[$linkText]($resolved)';
        } catch (_) {
          return '[$linkText]($href)';
        }
      },
    );

    // Bold & Italics
    text = text.replaceAllMapped(
      RegExp(r'<(?:strong|b)[^>]*>(.*?)</(?:strong|b)>', caseSensitive: false, dotAll: true),
      (m) => '**${_stripTags(m.group(1) ?? '').trim()}**',
    );
    text = text.replaceAllMapped(
      RegExp(r'<(?:em|i)[^>]*>(.*?)</(?:em|i)>', caseSensitive: false, dotAll: true),
      (m) => '*${_stripTags(m.group(1) ?? '').trim()}*',
    );

    // Blockquotes
    text = text.replaceAllMapped(
      RegExp(r'<blockquote[^>]*>(.*?)</blockquote>', caseSensitive: false, dotAll: true),
      (m) => '\n> ${_stripTags(m.group(1) ?? '').trim()}\n',
    );

    // List items
    text = text.replaceAllMapped(
      RegExp(r'<li[^>]*>(.*?)</li>', caseSensitive: false, dotAll: true),
      (m) => '\n- ${_stripTags(m.group(1) ?? '').trim()}',
    );

    // Paragraphs, divs, breaks
    text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    text = text.replaceAll(
      RegExp(r'</?(?:p|div|section|article|main|footer|header)[^>]*>', caseSensitive: false),
      '\n\n',
    );
    text = text.replaceAll(RegExp(r'<hr\s*/?>', caseSensitive: false), '\n\n---\n\n');

    // Strip all remaining tags
    text = _stripTags(text);

    // Decode HTML entities
    text = _decodeHtmlEntities(text);

    // Normalize spacing
    text = text.replaceAll(RegExp(r'[ \t]+'), ' ');
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

    if (title.isNotEmpty && !text.startsWith('# ')) {
      text = '# $title\n\n$text';
    }

    return text;
  }

  /// Converts HTML tables into clean GitHub-flavored Markdown tables.
  String _convertHtmlTablesToMarkdown(String html) {
    return html.replaceAllMapped(
      RegExp(r'<table[^>]*>(.*?)</table>', caseSensitive: false, dotAll: true),
      (tableMatch) {
        final tableBody = tableMatch.group(1) ?? '';
        final rowMatches = RegExp(r'<tr[^>]*>(.*?)</tr>', caseSensitive: false, dotAll: true)
            .allMatches(tableBody);

        if (rowMatches.isEmpty) return '';

        final parsedRows = <List<String>>[];
        for (final rowMatch in rowMatches) {
          final rowContent = rowMatch.group(1) ?? '';
          final cellMatches = RegExp(r'<(?:td|th)[^>]*>(.*?)</(?:td|th)>', caseSensitive: false, dotAll: true)
              .allMatches(rowContent);
          final cells = cellMatches
              .map((c) => _decodeHtmlEntities(_stripTags(c.group(1) ?? '')).trim().replaceAll('|', '/'))
              .toList();
          if (cells.isNotEmpty) {
            parsedRows.add(cells);
          }
        }

        if (parsedRows.isEmpty) return '';

        final maxCols = parsedRows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
        if (maxCols == 0) return '';

        final sb = StringBuffer('\n\n');
        final headers = parsedRows.first;
        final paddedHeaders = List<String>.generate(
          maxCols,
          (i) => i < headers.length && headers[i].isNotEmpty ? headers[i] : 'Col ${i + 1}',
        );

        sb.writeln('| ${paddedHeaders.join(" | ")} |');
        sb.writeln('| ${List.filled(maxCols, "---").join(" | ")} |');

        for (var i = 1; i < parsedRows.length; i++) {
          final row = parsedRows[i];
          final paddedCells = List<String>.generate(
            maxCols,
            (idx) => idx < row.length ? row[idx] : '',
          );
          sb.writeln('| ${paddedCells.join(" | ")} |');
        }
        sb.writeln();
        return sb.toString();
      },
    );
  }

  String _stripTags(String s) => s.replaceAll(RegExp(r'<[^>]+>'), ' ');

  String _decodeHtmlEntities(String s) {
    var out = s
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'");

    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });

    out = out.replaceAllMapped(RegExp(r'&#([0-9]+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });

    return out;
  }

  static const Set<String> _kBinaryExtensions = {
    'png', 'jpg', 'jpeg', 'gif', 'webp', 'svg', 'ico',
    'pdf', 'zip', 'gz', 'tar', 'bz2', '7z',
    'mp3', 'wav', 'ogg', 'm4a', 'flac',
    'mp4', 'avi', 'mkv', 'mov', 'webm',
    'exe', 'dll', 'so', 'dylib', 'bin', 'iso',
  };
}

