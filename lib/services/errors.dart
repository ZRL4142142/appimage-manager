/// 可直接展示给用户的管理器错误。
class AppManagerException implements Exception {
  const AppManagerException(this.message);
  final String message;

  @override
  String toString() => message;
}
