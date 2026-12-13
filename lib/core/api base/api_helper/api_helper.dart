import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:project_structure/core/api%20base/api_helper/api_interceptor.dart';

import '../api method/api_method.dart';
import 'api_logger.dart';

final getIt = GetIt.instance;

class ApiHelper {
  final Dio dio;
  ApiHelper._internal()
    : dio = Dio(
        BaseOptions(
          baseUrl: "",
          connectTimeout: Duration(seconds: 10),
          receiveTimeout: Duration(seconds: 15),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      ) {
    dio.interceptors.add(AuthInterceptor());
    dio.interceptors.add(ApiLogger());
  }

  static void setup() {
    getIt.registerLazySingleton(() => ApiHelper._internal());
    getIt.registerLazySingleton(() => ApiMethod(getIt<ApiHelper>().dio));
  }
}
