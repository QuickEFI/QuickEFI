/// 本地 MCP 服务的固定参数：服务实现与工具注册表共用。
class McpConfig {
  const McpConfig._();

  /// 只监听本机回环地址，局域网无法访问。
  static const String host = '127.0.0.1';

  /// MCP Streamable HTTP 端点路径。
  static const String rpcPath = '/mcp';

  /// 默认端口，尽量避开常见开发端口。
  static const int defaultPort = 48731;

  static const int minPort = 1024;
  static const int maxPort = 65535;

  static String endpointFor(int port) => 'http://$host:$port$rpcPath';
}
