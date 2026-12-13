import 'package:dio/dio.dart';


class AuthInterceptor extends Interceptor {
  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Check if this request requires authentication
    final bool requiresAuth = options.extra['requiresAuth'] ?? true;

    if (requiresAuth) {
      final String? accessToken = "token from localDB";

      if (accessToken != null && accessToken.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $accessToken';
      } else {
        // Optional: You can handle missing token case here
        // For example, reject the request or let it proceed without token
      }
    }

    super.onRequest(options, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final response = err.response;

    // Handle 401 Unauthorized - Token Expired
    if (response?.statusCode == 401 &&
        err.requestOptions.path != "refreshToken") {}

    super.onError(err, handler);
  }
}
