import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/category_model.dart';
import '../models/product_model.dart';

class ApiService {
  static const String baseUrl = 'http://192.168.0.112:8000';

  /// Resolves an image path to a full URL.
  /// If already a full URL (http/https), returns as-is.
  /// If a relative path, prepends the API base + /storage/.
  static String? resolveImageUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return '$baseUrl/storage/$path';
  }

  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  final http.Client _client = http.Client();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  Future<http.Response> _get(String url) async {
    debugPrint('[API] GET $url');
    try {
      final response = await _client
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 15));
      debugPrint('[API] Response ${response.statusCode} (${response.body.length} bytes)');
      return response;
    } catch (e) {
      debugPrint('[API] ERROR: $e');
      rethrow;
    }
  }

  /// Get the 4 main store categories (Build Store, Food Store, etc.)
  Future<List<CategoryModel>> getMainCategories() async {
    final response = await _get('$baseUrl/api/v1/categories/main');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>;
      debugPrint('[API] Loaded ${data.length} main categories');
      return data
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load main categories: ${response.statusCode}');
  }

  /// Get subcategories of a given category
  Future<List<CategoryModel>> getSubCategories(int parentId) async {
    final response = await _get('$baseUrl/api/v1/categories?parentId=$parentId');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>;
      return data
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load subcategories: ${response.statusCode}');
  }

  /// Get products for a category (includes all descendant categories)
  Future<ProductListResponse> getCategoryProducts(
    int categoryId, {
    int page = 1,
    int limit = 10,
  }) async {
    final response = await _get(
        '$baseUrl/api/v1/categories/$categoryId/products?page=$page&limit=$limit');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final result = ProductListResponse.fromJson(json);
      debugPrint('[API] Loaded ${result.products.length} products for category $categoryId');
      return result;
    }
    throw Exception('Failed to load products: ${response.statusCode}');
  }
}
