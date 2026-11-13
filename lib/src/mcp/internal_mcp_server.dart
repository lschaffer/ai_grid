import 'dart:convert';
import 'package:dart_mcp_core/dart_mcp_core.dart';

/// Base class for all internal ("in-process") MCP servers built into the app.
///
/// Follows the Model Context Protocol (MCP) tool/prompt/resource pattern
/// but executes locally in-process without requiring external daemon processes.
abstract class InternalMcpServer {
  /// Unique type identifier, e.g. 'fetch', 'web_search'.
  String get type;

  /// Human-readable display name.
  String get displayName;

  /// Short description of what this MCP server does.
  String get description;

  /// Icon name for UI display.
  String get iconName;

  /// JSON Schema describing the initialization parameters this server requires.
  Map<String, dynamic> get initParamSchema => const {
        'type': 'object',
        'properties': {},
      };

  /// Default initialization parameter values.
  Map<String, dynamic> get defaultInitParams => const {};

  /// Default system prompt tailored for this MCP server.
  String get defaultSystemPrompt;

  /// Initializes the server with task-specific or global parameters.
  Future<void> initialize(Map<String, dynamic> initParams) async {}

  /// List of available tools provided by this MCP server.
  List<McpToolDescriptor> get tools;

  /// Executes a specific tool by name with the given arguments.
  Future<Map<String, dynamic>> executeTool(
    String toolName,
    Map<String, dynamic> arguments,
  );

  /// Cleans up resources when the server is no longer needed.
  Future<void> dispose() async {}
}

/// Describes a single tool provided by an internal MCP server.
class McpToolDescriptor {
  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;
  final Map<String, dynamic>? returnType;

  const McpToolDescriptor({
    required this.name,
    required this.description,
    required this.inputSchema,
    this.returnType,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'description': description,
        'inputSchema': inputSchema,
        if (returnType != null) 'returnType': returnType,
      };
}

/// Wraps an [InternalMcpServer] tool descriptor into a native [McpLocalTool]
/// compatible with `dart_mcp_core`.
class InternalServerLocalTool extends McpLocalTool {
  final InternalMcpServer server;
  final McpToolDescriptor descriptor;

  InternalServerLocalTool({
    required this.server,
    required this.descriptor,
  });

  @override
  String get name => descriptor.name;

  @override
  String get description => descriptor.description;

  @override
  Map<String, dynamic> get inputSchema => descriptor.inputSchema;

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    try {
      final res = await server.executeTool(descriptor.name, arguments);
      final isErr = res.containsKey('error') && res['error'] != null;
      return MCPToolResult(
        isError: isErr,
        content: [
          MCPContent(
            type: 'text',
            text: isErr ? res['error'].toString() : jsonEncode(res),
          ),
        ],
      );
    } catch (e) {
      return MCPToolResult(
        isError: true,
        content: [MCPContent(type: 'text', text: 'Error executing $name: $e')],
      );
    }
  }

  /// Converts all tools of an [InternalMcpServer] into a list of [McpLocalTool].
  static List<McpLocalTool> adaptServer(InternalMcpServer server) {
    return server.tools
        .map((desc) => InternalServerLocalTool(server: server, descriptor: desc))
        .toList();
  }
}

