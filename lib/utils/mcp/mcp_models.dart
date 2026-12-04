/// MCP 工具与调用结果的最小模型，避免引入额外依赖。
typedef McpToolHandler = Future<McpToolResult> Function(
  Map<String, dynamic> arguments,
);

/// 一个可被 MCP 客户端调用的工具。
class McpTool {
  const McpTool({
    required this.name,
    required this.title,
    required this.description,
    required this.handler,
    this.inputSchema = const <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{},
      'additionalProperties': false,
    },
  });

  final String name;
  final String title;
  final String description;
  final Map<String, dynamic> inputSchema;
  final McpToolHandler handler;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'title': title,
        'description': description,
        'inputSchema': inputSchema,
      };
}

/// 工具执行结果：文本内容 + 是否出错。
class McpToolResult {
  const McpToolResult(this.text, {this.isError = false});

  factory McpToolResult.failed(String text) =>
      McpToolResult(text, isError: true);

  final String text;
  final bool isError;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'content': <Map<String, dynamic>>[
          <String, dynamic>{'type': 'text', 'text': text},
        ],
        'isError': isError,
      };
}
