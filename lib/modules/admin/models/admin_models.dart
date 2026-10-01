import 'package:flutter/material.dart';

// Deliberately not the stock Tailwind "indigo-600" every admin template
// ships with — a deep wine primary + warm bronze secondary reads as a
// considered, bespoke identity instead of a generic SaaS scaffold.
const Color kAdminPrimary = Color(0xFF7A2E3D);
const Color kAdminSecondary = Color(0xFF9C6B3F);

enum AdminOrderStatus {
  pending,
  processing,
  shipped,
  completed,
  cancelled,
  closed;

  String get label {
    switch (this) {
      case AdminOrderStatus.pending:
        return 'Pending';
      case AdminOrderStatus.processing:
        return 'Processing';
      case AdminOrderStatus.shipped:
        return 'Shipped';
      case AdminOrderStatus.completed:
        return 'Completed';
      case AdminOrderStatus.cancelled:
        return 'Cancelled';
      case AdminOrderStatus.closed:
        return 'Refunded';
    }
  }

  Color get color {
    switch (this) {
      case AdminOrderStatus.pending:
        return const Color(0xFFF59E0B);
      case AdminOrderStatus.processing:
        return const Color(0xFF9C6B3F);
      case AdminOrderStatus.shipped:
        return const Color(0xFF0EA5E9);
      case AdminOrderStatus.completed:
        return const Color(0xFF10B981);
      case AdminOrderStatus.cancelled:
        return const Color(0xFFE85C4B);
      case AdminOrderStatus.closed:
        return const Color(0xFF6B3550);
    }
  }

  /// Backend sends lowercase status strings (pending/processing/shipped/
  /// completed/cancelled, plus "closed" once a refund has been paid out and
  /// the order wrapped up — see AdminOrderController.ApplyApprovalEffects on
  /// the API side). Falls back to pending on anything unrecognized rather
  /// than throwing, so an unexpected string never crashes a screen.
  static AdminOrderStatus fromApi(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'processing':
        return AdminOrderStatus.processing;
      case 'shipped':
        return AdminOrderStatus.shipped;
      case 'completed':
        return AdminOrderStatus.completed;
      case 'cancelled':
      case 'canceled':
        return AdminOrderStatus.cancelled;
      case 'closed':
      case 'refunded':
        return AdminOrderStatus.closed;
      default:
        return AdminOrderStatus.pending;
    }
  }

  String get apiValue => name;
}

double _numToDouble(dynamic v) => (v as num?)?.toDouble() ?? 0.0;
int _numToInt(dynamic v) => (v as num?)?.toInt() ?? 0;
// .toLocal() matters here, not just correctness of the parse: the backend
// now correctly marks every timestamp as UTC (see
// Infrastructure/UtcDateTimeJsonConverters.cs on the API side), so
// DateTime.tryParse alone returns a UTC-kind DateTime — reading its
// .hour/.day directly (as every _fmt* helper in this module does) would
// still show the raw UTC clock time instead of the device's local time.
DateTime _parseDate(dynamic v) =>
    (DateTime.tryParse(v as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0))
        .toLocal();

/// Pagination envelope every list endpoint returns as `meta`.
class AdminPageMeta {
  final int total;
  final int currentPage;
  final int lastPage;
  final int perPage;

  const AdminPageMeta({
    required this.total,
    required this.currentPage,
    required this.lastPage,
    required this.perPage,
  });

  /// Most list endpoints send `{total, currentPage, lastPage, perPage}`, but
  /// the refunds endpoint sends the shorter `{total, page, limit, pages}` —
  /// fall back to those keys so both shapes parse without a second class.
  factory AdminPageMeta.fromJson(Map<String, dynamic> json) => AdminPageMeta(
    total: _numToInt(json['total']),
    currentPage: _numToInt(json['currentPage'] ?? json['page']),
    lastPage: _numToInt(json['lastPage'] ?? json['pages']),
    perPage: _numToInt(json['perPage'] ?? json['limit']),
  );

  static const empty = AdminPageMeta(
    total: 0,
    currentPage: 1,
    lastPage: 1,
    perPage: 20,
  );

  bool get hasMore => currentPage < lastPage;
}

class AdminStats {
  final int totalVendors;
  final int activeVendors;
  final int totalProducts;
  final int totalOrders;
  final int totalCustomers;
  final double totalRevenue;
  final double monthRevenue;
  final int pendingOrders;

  const AdminStats({
    required this.totalVendors,
    required this.activeVendors,
    required this.totalProducts,
    required this.totalOrders,
    required this.totalCustomers,
    required this.totalRevenue,
    required this.monthRevenue,
    required this.pendingOrders,
  });

  static const zero = AdminStats(
    totalVendors: 0,
    activeVendors: 0,
    totalProducts: 0,
    totalOrders: 0,
    totalCustomers: 0,
    totalRevenue: 0,
    monthRevenue: 0,
    pendingOrders: 0,
  );

  factory AdminStats.fromJson(Map<String, dynamic> json) => AdminStats(
    totalVendors: _numToInt(json['totalVendors']),
    activeVendors: _numToInt(json['activeVendors']),
    totalProducts: _numToInt(json['totalProducts']),
    totalOrders: _numToInt(json['totalOrders']),
    totalCustomers: _numToInt(json['totalCustomers']),
    totalRevenue: _numToDouble(json['totalRevenue']),
    monthRevenue: _numToDouble(json['monthRevenue']),
    pendingOrders: _numToInt(json['pendingOrders']),
  );
}

/// Lean vendor summary used in the Dashboard's "Recent Vendors" list
/// (backend `RecentVendorDto` — a strict subset of the full vendor fields).
class AdminRecentVendor {
  final int id;
  final String name;
  final int products;
  final int orders;
  final double revenue;
  final bool active;

  const AdminRecentVendor({
    required this.id,
    required this.name,
    required this.products,
    required this.orders,
    required this.revenue,
    required this.active,
  });

  factory AdminRecentVendor.fromJson(Map<String, dynamic> json) =>
      AdminRecentVendor(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        products: _numToInt(json['products']),
        orders: _numToInt(json['orders']),
        revenue: _numToDouble(json['revenue']),
        active: json['active'] as bool? ?? false,
      );
}

/// Lean order summary used in "Recent Orders" lists (backend
/// `RecentOrderDto`). Tapping one should fetch the full order by id via
/// [AdminOrderDetailScreen] rather than assuming these fields are complete.
class AdminRecentOrder {
  final int id;
  final String incrementId;
  final AdminOrderStatus status;
  final double grandTotal;
  final String customerName;
  final String vendorName;
  final int itemsCount;
  final String paymentMethod;
  final DateTime placedAt;

  const AdminRecentOrder({
    required this.id,
    required this.incrementId,
    required this.status,
    required this.grandTotal,
    required this.customerName,
    required this.vendorName,
    required this.itemsCount,
    required this.paymentMethod,
    required this.placedAt,
  });

  factory AdminRecentOrder.fromJson(Map<String, dynamic> json) =>
      AdminRecentOrder(
        id: _numToInt(json['id']),
        incrementId: json['incrementId'] as String? ?? '',
        status: AdminOrderStatus.fromApi(json['status'] as String?),
        grandTotal: _numToDouble(json['grandTotal']),
        customerName: json['customerName'] as String? ?? '',
        vendorName: json['vendorName'] as String? ?? '',
        itemsCount: _numToInt(json['itemsCount']),
        paymentMethod: json['paymentMethod'] as String? ?? '',
        placedAt: _parseDate(json['placedAt']),
      );
}

class AdminDashboardData {
  final AdminStats stats;
  final List<AdminRecentVendor> recentVendors;
  final List<AdminRecentOrder> recentOrders;

  const AdminDashboardData({
    required this.stats,
    required this.recentVendors,
    required this.recentOrders,
  });

  factory AdminDashboardData.fromJson(Map<String, dynamic> json) =>
      AdminDashboardData(
        stats: AdminStats.fromJson(
          json['stats'] as Map<String, dynamic>? ?? const {},
        ),
        recentVendors: (json['recentVendors'] as List<dynamic>? ?? const [])
            .map((e) => AdminRecentVendor.fromJson(e as Map<String, dynamic>))
            .toList(),
        recentOrders: (json['recentOrders'] as List<dynamic>? ?? const [])
            .map((e) => AdminRecentOrder.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class AdminVendor {
  final int id;
  final String name;
  final String? nameTe;
  final String email;
  final String phone;
  final String? address;
  final String city;
  final int products;
  final int orders;
  final double revenue;
  final double rating;
  bool active;
  // Home-page priority: a lower non-zero value surfaces this vendor's
  // products before everyone else's on the storefront home/category
  // listings (see CategoryController.QueryCategoryProductsAsync on the
  // backend). 0 = no explicit priority.
  int sortOrder;
  final DateTime joinedAt;
  // Which Area(s) this vendor serves (backend vendor_areas) — drives which
  // customers see this vendor's products/categories/banners. Empty = not
  // visible in any area yet.
  List<AdminAreaOption> areas;

  AdminVendor({
    required this.id,
    required this.name,
    this.nameTe,
    required this.email,
    required this.phone,
    this.address,
    required this.city,
    required this.products,
    required this.orders,
    required this.revenue,
    required this.rating,
    required this.active,
    this.sortOrder = 0,
    required this.joinedAt,
    this.areas = const [],
  });

  factory AdminVendor.fromJson(Map<String, dynamic> json) => AdminVendor(
    id: _numToInt(json['id']),
    name: json['name'] as String? ?? '',
    nameTe: json['nameTe'] as String?,
    email: json['email'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    address: json['address'] as String?,
    city: json['city'] as String? ?? '',
    products: _numToInt(json['products']),
    orders: _numToInt(json['orders']),
    revenue: _numToDouble(json['revenue']),
    rating: _numToDouble(json['rating']),
    active: json['active'] as bool? ?? false,
    sortOrder: _numToInt(json['sortOrder']),
    joinedAt: _parseDate(json['joinedAt']),
    areas: (json['areas'] as List<dynamic>? ?? const [])
        .map((e) => AdminAreaOption.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// A per-category override of a vendor's home-page priority — backend
/// `VendorCategorySortOrder` via
/// `/api/v1/admin/vendors/{vendorId}/category-priority`. When a row exists
/// for the category being browsed, it replaces (not adds to)
/// [AdminVendor.sortOrder] for that listing only — lets Vendor A rank first
/// in one category while Vendor B ranks first in another. See
/// CategoryController.QueryCategoryProductsAsync on the backend.
class AdminVendorCategorySortOrder {
  final int id;
  final int vendorId;
  int categoryId;
  String? categoryName;
  int sortOrder;
  bool active;

  /// Null for a normal single add. Shared by every row created together via
  /// the "scope to several categories at once" bulk-add — purely a display
  /// grouping key (see backend `VendorCategorySortOrder.GroupId`); each row
  /// is still fully independent once created.
  final String? groupId;

  AdminVendorCategorySortOrder({
    required this.id,
    required this.vendorId,
    required this.categoryId,
    this.categoryName,
    required this.sortOrder,
    required this.active,
    this.groupId,
  });

  factory AdminVendorCategorySortOrder.fromJson(Map<String, dynamic> json) => AdminVendorCategorySortOrder(
    id: _numToInt(json['id']),
    vendorId: _numToInt(json['vendorId']),
    categoryId: _numToInt(json['categoryId']),
    categoryName: json['categoryName'] as String?,
    sortOrder: _numToInt(json['sortOrder']),
    active: json['isActive'] as bool? ?? true,
    groupId: json['groupId'] as String?,
  );
}

/// Lean vendor entry for the product form's vendor picker — just enough to
/// list and select, no product/order/revenue aggregates (see
/// AdminVendorsController.Lookup on the backend).
class AdminVendorOption {
  final int id;
  final String name;
  final String? nameTe;
  final bool active;

  const AdminVendorOption({
    required this.id,
    required this.name,
    this.nameTe,
    required this.active,
  });

  factory AdminVendorOption.fromJson(Map<String, dynamic> json) =>
      AdminVendorOption(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        nameTe: json['nameTe'] as String?,
        active: json['active'] as bool? ?? true,
      );
}

class AdminVendorStats {
  final int totalProducts;
  final int inStockProducts;
  final int totalOrders;
  final int pendingOrders;
  final double totalRevenue;
  final int completedOrders;

  const AdminVendorStats({
    required this.totalProducts,
    required this.inStockProducts,
    required this.totalOrders,
    required this.pendingOrders,
    required this.totalRevenue,
    required this.completedOrders,
  });

  factory AdminVendorStats.fromJson(Map<String, dynamic> json) =>
      AdminVendorStats(
        totalProducts: _numToInt(json['totalProducts']),
        inStockProducts: _numToInt(json['inStockProducts']),
        totalOrders: _numToInt(json['totalOrders']),
        pendingOrders: _numToInt(json['pendingOrders']),
        totalRevenue: _numToDouble(json['totalRevenue']),
        completedOrders: _numToInt(json['completedOrders']),
      );
}

/// Lean product summary used in Vendor Detail's "recent products" (backend
/// `VendorProductDto` — fewer fields than the full [AdminProduct]).
class AdminRecentProduct {
  final int id;
  final String name;
  final double price;
  final double? specialPrice;
  final String categoryName;
  final bool inStock;

  const AdminRecentProduct({
    required this.id,
    required this.name,
    required this.price,
    this.specialPrice,
    required this.categoryName,
    required this.inStock,
  });

  factory AdminRecentProduct.fromJson(Map<String, dynamic> json) =>
      AdminRecentProduct(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        price: _numToDouble(json['price']),
        specialPrice: json['specialPrice'] == null
            ? null
            : _numToDouble(json['specialPrice']),
        categoryName: json['categoryName'] as String? ?? '',
        inStock: json['inStock'] as bool? ?? false,
      );
}

class AdminVendorDetail {
  final int id;
  final String name;
  final String? nameTe;
  final String email;
  final String phone;
  final String? address;
  final String city;
  final double rating;
  bool active;
  final DateTime joinedAt;
  final AdminVendorStats stats;
  final List<AdminRecentProduct> recentProducts;
  final List<AdminRecentOrder> recentOrders;
  // The areas this vendor actually serves — used to scope any
  // narrower-than-vendor area picker (e.g. a product's own "Restrict to
  // Areas" field) to only areas that make sense for this vendor.
  final List<AdminAreaOption> areas;

  AdminVendorDetail({
    required this.id,
    required this.name,
    this.nameTe,
    required this.email,
    required this.phone,
    this.address,
    required this.city,
    required this.rating,
    required this.active,
    required this.joinedAt,
    required this.stats,
    required this.recentProducts,
    required this.recentOrders,
    this.areas = const [],
  });

  factory AdminVendorDetail.fromJson(Map<String, dynamic> json) =>
      AdminVendorDetail(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        nameTe: json['nameTe'] as String?,
        email: json['email'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        address: json['address'] as String?,
        city: json['city'] as String? ?? '',
        rating: _numToDouble(json['rating']),
        active: json['active'] as bool? ?? false,
        joinedAt: _parseDate(json['joinedAt']),
        stats: AdminVendorStats.fromJson(
          json['stats'] as Map<String, dynamic>? ?? const {},
        ),
        recentProducts: (json['recentProducts'] as List<dynamic>? ?? const [])
            .map((e) => AdminRecentProduct.fromJson(e as Map<String, dynamic>))
            .toList(),
        recentOrders: (json['recentOrders'] as List<dynamic>? ?? const [])
            .map((e) => AdminRecentOrder.fromJson(e as Map<String, dynamic>))
            .toList(),
        areas: (json['areas'] as List<dynamic>? ?? const [])
            .map((e) => AdminAreaOption.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class AdminProduct {
  final int id;
  final String sku;
  final String name;
  final double price;
  final double? specialPrice;
  final String categoryName;
  final int? categoryId;
  final String vendorName;
  final bool inStock;
  final int stockQty;
  final double avgRating;
  final int reviewsCount;
  bool active;
  int? imageId;
  String? imageUrl;
  final int variantCount;
  final String? shortDescription;
  final String? description;
  final String? nameTe;
  final String? shortDescriptionTe;
  final String? descriptionTe;
  final int minQty;
  final int? maxQty;
  // Display order among this product's own vendor's other products (see
  // AdminVendorsController.ReorderProducts on the backend). 0 = no explicit
  // order. Mutable so the vendor products screen can update it in place
  // after a reorder, same convention as AdminCategory.position.
  int vendorSortOrder;
  // Top-level (main) category this product rolls up to — one of the ~4
  // home-tab categories. Only populated when the vendor products list
  // isn't scoped to one category (see AdminVendorsController.GetVendorProducts);
  // used to render section headers on the vendor products screen.
  final int? mainCategoryId;
  final String? mainCategoryName;
  // Optional narrowing below the vendor's own areas (see
  // Models/Catalog/ProductArea.cs on the backend). Empty means no
  // override — this product follows the vendor's own areas everywhere.
  List<AdminAreaOption> areas;

  AdminProduct({
    required this.id,
    required this.sku,
    required this.name,
    required this.price,
    this.specialPrice,
    required this.categoryName,
    this.categoryId,
    required this.vendorName,
    required this.inStock,
    required this.stockQty,
    required this.avgRating,
    required this.reviewsCount,
    required this.active,
    this.imageId,
    this.imageUrl,
    this.variantCount = 0,
    this.shortDescription,
    this.description,
    this.nameTe,
    this.shortDescriptionTe,
    this.descriptionTe,
    this.minQty = 1,
    this.maxQty,
    this.vendorSortOrder = 0,
    this.mainCategoryId,
    this.mainCategoryName,
    this.areas = const [],
  });

  double get effectivePrice => specialPrice ?? price;
  int get discountPercent =>
      specialPrice != null && specialPrice! > 0 && price > 0
      ? ((price - specialPrice!) / price * 100).round()
      : 0;

  factory AdminProduct.fromJson(Map<String, dynamic> json) => AdminProduct(
    id: _numToInt(json['id']),
    sku: json['sku'] as String? ?? '',
    name: json['name'] as String? ?? '',
    price: _numToDouble(json['price']),
    specialPrice: json['specialPrice'] == null
        ? null
        : _numToDouble(json['specialPrice']),
    categoryName: json['categoryName'] as String? ?? '',
    categoryId: json['categoryId'] == null
        ? null
        : _numToInt(json['categoryId']),
    vendorName: json['vendorName'] as String? ?? '',
    inStock: json['inStock'] as bool? ?? false,
    stockQty: _numToInt(json['stockQty']),
    avgRating: _numToDouble(json['avgRating']),
    reviewsCount: _numToInt(json['reviewsCount']),
    active: json['active'] as bool? ?? false,
    imageId: json['imageId'] == null ? null : _numToInt(json['imageId']),
    imageUrl: json['imageUrl'] as String?,
    variantCount: _numToInt(json['variantCount']),
    shortDescription: json['shortDescription'] as String?,
    description: json['description'] as String?,
    nameTe: json['nameTe'] as String?,
    shortDescriptionTe: json['shortDescriptionTe'] as String?,
    descriptionTe: json['descriptionTe'] as String?,
    minQty: _numToInt(json['minQty']) ?? 1,
    maxQty: json['maxQty'] == null ? null : _numToInt(json['maxQty']),
    vendorSortOrder: _numToInt(json['vendorSortOrder']),
    mainCategoryId: json['mainCategoryId'] == null
        ? null
        : _numToInt(json['mainCategoryId']),
    mainCategoryName: json['mainCategoryName'] as String?,
    areas: (json['areas'] as List<dynamic>? ?? const [])
        .map((e) => AdminAreaOption.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// One photo in a product's gallery (backend `AdminProductImageDto`).
/// The lowest-position image is the primary/thumbnail shown everywhere
/// else in the app.
class AdminProductImage {
  final int id;
  final String? url;
  final int position;

  const AdminProductImage({required this.id, this.url, required this.position});

  factory AdminProductImage.fromJson(Map<String, dynamic> json) =>
      AdminProductImage(
        id: _numToInt(json['id']),
        url: json['url'] as String?,
        position: _numToInt(json['position']),
      );
}

/// One row that failed during a product Excel import (backend
/// `ImportProductRowError`) — the row number matches the row in the
/// uploaded spreadsheet (1-based, header is row 1) so the admin can find
/// and fix it directly.
class AdminImportRowError {
  final int row;
  final String? sku;
  final String message;

  const AdminImportRowError({required this.row, this.sku, required this.message});

  factory AdminImportRowError.fromJson(Map<String, dynamic> json) =>
      AdminImportRowError(
        row: _numToInt(json['row']),
        sku: json['sku'] as String?,
        message: json['message'] as String? ?? '',
      );
}

/// Summary returned after a product Excel import (backend
/// `ImportProductsResponse`) — rows are processed in batches of 50 on the
/// server, so a failure in one batch never blocks the others; every row's
/// outcome is reflected here individually.
class AdminImportResult {
  final int totalRows;
  final int successCount;
  final int failedCount;
  final int createdCount;
  final int updatedCount;
  // Row matched an existing product but every value already equalled what
  // was already stored — no DB write happened for it. Kept separate from
  // updatedCount so re-importing an unmodified export doesn't read as if
  // it changed every row when really only a few were actually edited.
  final int unchangedCount;
  final List<AdminImportRowError> errors;
  final String message;

  const AdminImportResult({
    required this.totalRows,
    required this.successCount,
    required this.failedCount,
    required this.createdCount,
    required this.updatedCount,
    required this.unchangedCount,
    required this.errors,
    required this.message,
  });

  factory AdminImportResult.fromJson(Map<String, dynamic> json) =>
      AdminImportResult(
        totalRows: _numToInt(json['totalRows']),
        successCount: _numToInt(json['successCount']),
        failedCount: _numToInt(json['failedCount']),
        createdCount: _numToInt(json['createdCount']),
        updatedCount: _numToInt(json['updatedCount']),
        unchangedCount: _numToInt(json['unchangedCount']),
        errors: (json['errors'] as List<dynamic>? ?? const [])
            .map((e) => AdminImportRowError.fromJson(e as Map<String, dynamic>))
            .toList(),
        message: json['message'] as String? ?? '',
      );
}

/// A real, independently-purchasable variant product (e.g. "1kg" of a
/// weight-configurable product) — backend `AdminProductVariantDto`.
class AdminProductVariant {
  final int id;
  final String value; // e.g. "1kg"
  final String label; // e.g. "Weight"
  final double price;
  final double? specialPrice;
  final int stockQty;
  final bool inStock;
  final bool active;
  final int minQty;
  final int? maxQty;

  const AdminProductVariant({
    required this.id,
    required this.value,
    required this.label,
    required this.price,
    this.specialPrice,
    required this.stockQty,
    required this.inStock,
    required this.active,
    this.minQty = 1,
    this.maxQty,
  });

  double get effectivePrice => specialPrice ?? price;

  factory AdminProductVariant.fromJson(Map<String, dynamic> json) =>
      AdminProductVariant(
        id: _numToInt(json['id']),
        value: json['value'] as String? ?? '',
        label: json['label'] as String? ?? '',
        price: _numToDouble(json['price']),
        specialPrice: json['specialPrice'] == null
            ? null
            : _numToDouble(json['specialPrice']),
        stockQty: _numToInt(json['stockQty']),
        inStock: json['inStock'] as bool? ?? false,
        active: json['active'] as bool? ?? false,
        minQty: _numToInt(json['minQty']) ?? 1,
        maxQty: json['maxQty'] == null ? null : _numToInt(json['maxQty']),
      );
}

class AdminOrderItem {
  final int? id;
  final String name;
  final int qty;
  final int qtyCanceled;
  final double price;
  final String vendorName;

  const AdminOrderItem({
    this.id,
    required this.name,
    required this.qty,
    this.qtyCanceled = 0,
    required this.price,
    this.vendorName = '',
  });

  int get remainingQty => qty - qtyCanceled;
  bool get isFullyCanceled => remainingQty <= 0;

  factory AdminOrderItem.fromJson(Map<String, dynamic> json) => AdminOrderItem(
    id: json['id'] == null ? null : _numToInt(json['id']),
    name: json['name'] as String? ?? '',
    qty: _numToInt(json['qty']),
    qtyCanceled: _numToInt(json['qtyCanceled']),
    price: _numToDouble(json['price']),
    vendorName: json['vendorName'] as String? ?? '',
  );
}

class AdminOrder {
  final int id;
  final String incrementId;
  final DateTime placedAt;
  AdminOrderStatus status;
  final double grandTotal;
  final int itemsCount;
  final String customerName;
  final String customerPhone;
  final String vendorName;
  final String paymentMethod;

  /// True for cash-on-delivery orders (backend `OrderListDto`/`OrderDetailDto`
  /// .IsCod, a real `Payment.Method == "cashondelivery"` check — not a guess
  /// off the display string in [paymentMethod]). COD collects no money until
  /// delivery, so the admin UI uses this to decide when "Issue Refund" makes
  /// sense to offer.
  final bool isCod;

  /// Null until the order is actually delivered — see backend
  /// `OrderDetailDto.DeliveredAt`. Only present on the detail response, not
  /// the list one. Paired with [refundWindowDays] to compute
  /// [isPastRefundWindow] without re-deriving the business rule.
  final DateTime? deliveredAt;

  /// Admin-configurable — how many days after delivery "Issue Refund" stays
  /// available. Backend default is 7 when no admin override has been saved.
  final int? refundWindowDays;

  final String deliveryAddress;

  // The ordering customer's own Area (orders have no AreaId of their own) —
  // null means that customer never completed area selection, which is also
  // why such an order never shows up under an area-specific admin filter,
  // only under "All".
  final int? areaId;
  final String? areaName;

  /// Only populated on the detail response, not the list one.
  final double subTotal;
  final double taxAmount;
  final double shippingAmount;
  final double discountAmount;
  final double extraChargesTotal;
  final List<AdminOrderExtraCharge> extraCharges;

  final List<AdminOrderItem> items;

  AdminOrder({
    required this.id,
    required this.incrementId,
    required this.placedAt,
    required this.status,
    required this.grandTotal,
    required this.itemsCount,
    required this.customerName,
    required this.customerPhone,
    required this.vendorName,
    required this.paymentMethod,
    this.isCod = false,
    this.deliveredAt,
    this.refundWindowDays,
    required this.deliveryAddress,
    this.areaId,
    this.areaName,
    this.subTotal = 0,
    this.taxAmount = 0,
    this.shippingAmount = 0,
    this.discountAmount = 0,
    this.extraChargesTotal = 0,
    this.extraCharges = const [],
    required this.items,
  });

  /// True once delivered and past the admin-configured refund window.
  /// Undelivered orders (`deliveredAt == null`) are never time-limited.
  bool get isPastRefundWindow {
    final delivered = deliveredAt;
    if (delivered == null) return false;
    final days = refundWindowDays ?? 7;
    return DateTime.now().isAfter(delivered.add(Duration(days: days)));
  }

  /// From the list endpoints (`OrderListDto`) — no `items`.
  factory AdminOrder.fromListJson(Map<String, dynamic> json) => AdminOrder(
    id: _numToInt(json['id']),
    incrementId: json['incrementId'] as String? ?? '',
    placedAt: _parseDate(json['placedAt']),
    status: AdminOrderStatus.fromApi(json['status'] as String?),
    grandTotal: _numToDouble(json['grandTotal']),
    itemsCount: _numToInt(json['itemsCount']),
    customerName: json['customerName'] as String? ?? '',
    customerPhone: json['customerPhone'] as String? ?? '',
    vendorName: json['vendorName'] as String? ?? '',
    paymentMethod: json['paymentMethod'] as String? ?? '',
    isCod: json['isCod'] as bool? ?? false,
    deliveryAddress: json['deliveryAddress'] as String? ?? '',
    areaId: json['areaId'] as int?,
    areaName: json['areaName'] as String?,
    items: const [],
  );

  /// From the detail endpoint (`OrderDetailDto`) — has `items`, no
  /// `customerPhone`/`deliveryAddress` gaps (all present).
  factory AdminOrder.fromDetailJson(Map<String, dynamic> json) => AdminOrder(
    id: _numToInt(json['id']),
    incrementId: json['incrementId'] as String? ?? '',
    placedAt: _parseDate(json['placedAt']),
    status: AdminOrderStatus.fromApi(json['status'] as String?),
    grandTotal: _numToDouble(json['grandTotal']),
    itemsCount: _numToInt(json['itemsCount']),
    customerName: json['customerName'] as String? ?? '',
    customerPhone: json['customerPhone'] as String? ?? '',
    vendorName: json['vendorName'] as String? ?? '',
    paymentMethod: json['paymentMethod'] as String? ?? '',
    isCod: json['isCod'] as bool? ?? false,
    deliveredAt: json['deliveredAt'] == null
        ? null
        : _parseDate(json['deliveredAt']),
    refundWindowDays: (json['refundWindowDays'] as num?)?.toInt(),
    deliveryAddress: json['deliveryAddress'] as String? ?? '',
    subTotal: _numToDouble(json['subTotal']),
    taxAmount: _numToDouble(json['taxAmount']),
    shippingAmount: _numToDouble(json['shippingAmount']),
    discountAmount: _numToDouble(json['discountAmount']),
    extraChargesTotal: _numToDouble(json['extraChargesTotal']),
    extraCharges: (json['extraCharges'] as List<dynamic>? ?? const [])
        .map((e) => AdminOrderExtraCharge.fromJson(e as Map<String, dynamic>))
        .toList(),
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((e) => AdminOrderItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// One itemized extra-charge line applied to the order at placement time —
/// backend `OrderExtraChargeDto`.
class AdminOrderExtraCharge {
  final int id;
  final String name;
  final String chargeType;
  final double rate;
  final double amount;

  const AdminOrderExtraCharge({
    required this.id,
    required this.name,
    required this.chargeType,
    required this.rate,
    required this.amount,
  });

  factory AdminOrderExtraCharge.fromJson(Map<String, dynamic> json) =>
      AdminOrderExtraCharge(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        chargeType: json['chargeType'] as String? ?? 'fixed',
        rate: _numToDouble(json['rate']),
        amount: _numToDouble(json['amount']),
      );
}

/// One line item within a refund request (backend `FormatRefundSummary` item
/// shape) — the product/qty/amount being refunded, tied back to the
/// original order item via [orderItemId].
class AdminRefundItem {
  final int id;
  final String name;
  final String? sku;
  final int qty;
  final double price;
  final double total;
  final int? orderItemId;

  const AdminRefundItem({
    required this.id,
    required this.name,
    this.sku,
    required this.qty,
    required this.price,
    required this.total,
    this.orderItemId,
  });

  factory AdminRefundItem.fromJson(Map<String, dynamic> json) =>
      AdminRefundItem(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        sku: json['sku'] as String?,
        qty: _numToInt(json['qty']),
        price: _numToDouble(json['price']),
        total: _numToDouble(json['total']),
        orderItemId: json['order_item_id'] == null
            ? null
            : _numToInt(json['order_item_id']),
      );
}

/// A customer refund request (backend `FormatRefundSummary` via
/// `/api/v1/admin/refunds`). Unlike every other admin DTO this one is
/// serialized with snake_case keys straight off anonymous C# objects — not
/// run through the app-wide camelCase policy — so parsing intentionally
/// reads snake_case here.
class AdminRefund {
  final int id;
  final int orderId;
  String state; // 'pending' | 'approved' | 'refunded' | 'rejected'
  final double grandTotal;
  final double subTotal;
  final String? reason;
  String? rejectionReason;
  final String? orderIncrementId;
  final String? orderStatus;
  final String? customerName;
  final String? customerEmail;
  // The ordering customer's own Area (refunds are order-derived, no AreaId
  // of their own) — null means that customer never completed area
  // selection.
  final int? areaId;
  final String? areaName;
  final List<AdminRefundItem> items;
  final DateTime createdAt;
  final DateTime updatedAt;

  AdminRefund({
    required this.id,
    required this.orderId,
    required this.state,
    required this.grandTotal,
    required this.subTotal,
    this.reason,
    this.rejectionReason,
    this.orderIncrementId,
    this.orderStatus,
    this.customerName,
    this.customerEmail,
    this.areaId,
    this.areaName,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isPending => state == 'pending';

  /// Admin approved the claim but hasn't confirmed sending the money yet —
  /// see `mark-paid` on the API side.
  bool get isApprovedAwaitingPayment => state == 'approved';

  factory AdminRefund.fromJson(Map<String, dynamic> json) => AdminRefund(
    id: _numToInt(json['id']),
    orderId: _numToInt(json['order_id']),
    state: json['state'] as String? ?? 'pending',
    grandTotal: _numToDouble(json['grand_total']),
    subTotal: _numToDouble(json['sub_total']),
    reason: json['reason'] as String?,
    rejectionReason: json['rejection_reason'] as String?,
    orderIncrementId: json['order_increment_id'] as String?,
    orderStatus: json['order_status'] as String?,
    customerName: json['customer_name'] as String?,
    customerEmail: json['customer_email'] as String?,
    areaId: json['area_id'] as int?,
    areaName: json['area_name'] as String?,
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((e) => AdminRefundItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    createdAt: _parseDate(json['created_at']),
    updatedAt: _parseDate(json['updated_at']),
  );
}

class AdminCustomer {
  final int id;
  final String name;
  final String email;
  final String phone;
  final String city;
  final int orders;
  final double totalSpent;
  final DateTime joinedAt;
  bool active;
  // From the customer's most recently active device — null when they've
  // never registered one (e.g. web-only, or never granted push permission).
  final String? appVersion;
  final String? platform;
  // The delivery Area this customer picked (or was silently defaulted
  // into) — null means they never completed area selection at all (e.g. a
  // pre-existing seed account), which is also why they never show up under
  // an area-specific filter, only under "All".
  final int? areaId;
  final String? areaName;

  AdminCustomer({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.city,
    required this.orders,
    required this.totalSpent,
    required this.joinedAt,
    required this.active,
    this.appVersion,
    this.platform,
    this.areaId,
    this.areaName,
  });

  factory AdminCustomer.fromJson(Map<String, dynamic> json) => AdminCustomer(
    id: _numToInt(json['id']),
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    city: json['city'] as String? ?? '',
    orders: _numToInt(json['orders']),
    totalSpent: _numToDouble(json['totalSpent']),
    joinedAt: _parseDate(json['joinedAt']),
    active: json['active'] as bool? ?? false,
    appVersion: json['appVersion'] as String?,
    platform: json['platform'] as String?,
    areaId: json['areaId'] as int?,
    areaName: json['areaName'] as String?,
  );
}

/// One platform's app-update policy — see AdminAppUpdateController.
/// `minVersion` is the hard floor (below it, users are force-blocked);
/// `latestVersion` at/above `minVersion` gets a dismissible nudge instead.
class AdminAppUpdatePlatform {
  String latestVersion;
  String minVersion;
  String storeUrl;
  String message;

  AdminAppUpdatePlatform({
    this.latestVersion = '',
    this.minVersion = '',
    this.storeUrl = '',
    this.message = '',
  });

  factory AdminAppUpdatePlatform.fromJson(Map<String, dynamic> json) => AdminAppUpdatePlatform(
    latestVersion: json['latestVersion'] as String? ?? '',
    minVersion: json['minVersion'] as String? ?? '',
    storeUrl: json['storeUrl'] as String? ?? '',
    message: json['message'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'latestVersion': latestVersion,
    'minVersion': minVersion,
    'storeUrl': storeUrl,
    'message': message,
  };
}

class AdminAppUpdateSettings {
  AdminAppUpdatePlatform android;
  AdminAppUpdatePlatform ios;

  AdminAppUpdateSettings({required this.android, required this.ios});

  factory AdminAppUpdateSettings.fromJson(Map<String, dynamic> json) => AdminAppUpdateSettings(
    android: AdminAppUpdatePlatform.fromJson(json['android'] as Map<String, dynamic>? ?? const {}),
    ios: AdminAppUpdatePlatform.fromJson(json['ios'] as Map<String, dynamic>? ?? const {}),
  );
}

/// Global admin transaction row (backend `TransactionDto` —
/// `/api/v1/admin/transactions`). Distinct shape from [AdminVendorTransaction]
/// (isCredit vs type, title-case status, always carries vendorName).
class AdminTransaction {
  final int id;
  final String orderId;
  final String vendorName;
  final DateTime date;
  final double amount;
  final bool isCredit;
  final String status;
  final String paymentMethod;
  // The ordering customer's own Area (transactions are order-derived, no
  // AreaId of their own) — null means that customer never completed area
  // selection.
  final int? areaId;
  final String? areaName;

  AdminTransaction({
    required this.id,
    required this.orderId,
    required this.vendorName,
    required this.date,
    required this.amount,
    required this.isCredit,
    required this.status,
    required this.paymentMethod,
    this.areaId,
    this.areaName,
  });

  factory AdminTransaction.fromJson(Map<String, dynamic> json) =>
      AdminTransaction(
        id: _numToInt(json['id']),
        orderId: json['orderId'] as String? ?? '',
        vendorName: json['vendorName'] as String? ?? '',
        date: _parseDate(json['date']),
        amount: _numToDouble(json['amount']),
        isCredit: json['isCredit'] as bool? ?? false,
        status: json['status'] as String? ?? '',
        paymentMethod: json['paymentMethod'] as String? ?? '',
        areaId: json['areaId'] as int?,
        areaName: json['areaName'] as String?,
      );
}

/// Vendor-scoped transaction row (backend `VendorTransactionDto` —
/// `/api/v1/admin/vendors/{id}/transactions`). Note: this endpoint is
/// currently a backend stub that always returns an empty list — the UI
/// should render its normal empty state, not an error, when this is empty.
class AdminVendorTransaction {
  final int id;
  final String orderId;
  final DateTime date;
  final double amount;
  final String type; // 'credit' | 'debit'
  final String status; // 'settled' | 'pending' | 'failed'
  final String paymentMethod;
  final String? note;

  const AdminVendorTransaction({
    required this.id,
    required this.orderId,
    required this.date,
    required this.amount,
    required this.type,
    required this.status,
    required this.paymentMethod,
    this.note,
  });

  bool get isCredit => type == 'credit';

  factory AdminVendorTransaction.fromJson(Map<String, dynamic> json) =>
      AdminVendorTransaction(
        id: _numToInt(json['id']),
        orderId: json['orderId'] as String? ?? '',
        date: _parseDate(json['date']),
        amount: _numToDouble(json['amount']),
        type: json['type'] as String? ?? 'credit',
        status: json['status'] as String? ?? 'pending',
        paymentMethod: json['paymentMethod'] as String? ?? '',
        note: json['note'] as String?,
      );
}

class AdminVendorTransactionSummary {
  final double totalSettled;
  final double totalPending;
  final double totalRefunds;

  const AdminVendorTransactionSummary({
    required this.totalSettled,
    required this.totalPending,
    required this.totalRefunds,
  });

  static const zero = AdminVendorTransactionSummary(
    totalSettled: 0,
    totalPending: 0,
    totalRefunds: 0,
  );

  factory AdminVendorTransactionSummary.fromJson(Map<String, dynamic> json) =>
      AdminVendorTransactionSummary(
        totalSettled: _numToDouble(json['totalSettled']),
        totalPending: _numToDouble(json['totalPending']),
        totalRefunds: _numToDouble(json['totalRefunds']),
      );
}

class AdminTransactionSummary {
  final double totalSettled;
  final double totalPending;
  final double totalRefunded;

  const AdminTransactionSummary({
    required this.totalSettled,
    required this.totalPending,
    required this.totalRefunded,
  });

  static const zero = AdminTransactionSummary(
    totalSettled: 0,
    totalPending: 0,
    totalRefunded: 0,
  );

  factory AdminTransactionSummary.fromJson(Map<String, dynamic> json) =>
      AdminTransactionSummary(
        totalSettled: _numToDouble(json['totalSettled']),
        totalPending: _numToDouble(json['totalPending']),
        totalRefunded: _numToDouble(json['totalRefunded']),
      );
}

/// Homepage promotional banner (backend `ScrapedBanner` via
/// `/api/v1/admin/banners`). `siteKey` is one of foodstore/buildstore/store/services
/// — the four top-level store home screens each carousel appears on.
/// What tapping a banner does — mirrors `BannerLinkType` on the customer app
/// side (lib/data/models/banner_model.dart) and `AdminBannerController`'s
/// `ValidLinkTypes` on the API side.
enum AdminBannerLinkType {
  none,
  url,
  category,
  product,
  vendor;

  String get apiValue => name;

  String get label {
    switch (this) {
      case AdminBannerLinkType.none:
        return 'None';
      case AdminBannerLinkType.url:
        return 'URL';
      case AdminBannerLinkType.category:
        return 'Category';
      case AdminBannerLinkType.product:
        return 'Product';
      case AdminBannerLinkType.vendor:
        return 'Vendor';
    }
  }

  static AdminBannerLinkType fromApi(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'url':
        return AdminBannerLinkType.url;
      case 'category':
        return AdminBannerLinkType.category;
      case 'product':
        return AdminBannerLinkType.product;
      case 'vendor':
        return AdminBannerLinkType.vendor;
      default:
        return AdminBannerLinkType.none;
    }
  }
}

class AdminBanner {
  final int id;
  String siteKey;
  String? imageUrl;
  String? title;
  String? subtitle;
  AdminBannerLinkType linkType;
  String? linkUrl;
  int? categoryId;
  String? categoryName;
  int? productId;
  String? productName;
  int? vendorId;
  String? vendorName;
  int sortOrder;
  // Explicit area scoping — only meaningful when vendorId is null (a
  // vendor-linked banner's real scoping is derived from that vendor's own
  // areas instead). Empty + vendorId null = visible everywhere.
  List<AdminAreaOption> areas;

  AdminBanner({
    required this.id,
    required this.siteKey,
    this.imageUrl,
    this.title,
    this.subtitle,
    this.linkType = AdminBannerLinkType.none,
    this.linkUrl,
    this.categoryId,
    this.categoryName,
    this.productId,
    this.productName,
    this.vendorId,
    this.vendorName,
    required this.sortOrder,
    this.areas = const [],
  });

  factory AdminBanner.fromJson(Map<String, dynamic> json) => AdminBanner(
    id: _numToInt(json['id']),
    siteKey: json['siteKey'] as String? ?? '',
    imageUrl: json['imageUrl'] as String?,
    title: json['title'] as String?,
    subtitle: json['subtitle'] as String?,
    linkType: AdminBannerLinkType.fromApi(json['linkType'] as String?),
    linkUrl: json['linkUrl'] as String?,
    categoryId: json['categoryId'] == null
        ? null
        : _numToInt(json['categoryId']),
    categoryName: json['categoryName'] as String?,
    productId: json['productId'] == null ? null : _numToInt(json['productId']),
    productName: json['productName'] as String?,
    vendorId: json['vendorId'] == null ? null : _numToInt(json['vendorId']),
    vendorName: json['vendorName'] as String?,
    sortOrder: _numToInt(json['sortOrder']),
    areas: (json['areas'] as List<dynamic>? ?? const [])
        .map((e) => AdminAreaOption.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// The home-screen "roadblock" popup — a one-time interstitial shown when
/// the app opens, regardless of which store section (Food Store, Build
/// Store, etc.) is selected. Reuses [AdminBannerLinkType] since the
/// tap-navigation rules are identical to banners; unlike banners there's no
/// site scoping, no title/subtitle (the whole creative is baked into the
/// image), and it has an [isActive] on/off switch.
class AdminRoadblock {
  final int id;
  String? imageUrl;
  AdminBannerLinkType linkType;
  String? linkUrl;
  int? categoryId;
  String? categoryName;
  int? productId;
  String? productName;
  int? vendorId;
  String? vendorName;
  int sortOrder;
  bool isActive;
  // Same semantics as AdminBanner.areas — see its remarks.
  List<AdminAreaOption> areas;

  AdminRoadblock({
    required this.id,
    this.imageUrl,
    this.linkType = AdminBannerLinkType.none,
    this.linkUrl,
    this.categoryId,
    this.categoryName,
    this.productId,
    this.productName,
    this.vendorId,
    this.vendorName,
    required this.sortOrder,
    this.isActive = true,
    this.areas = const [],
  });

  factory AdminRoadblock.fromJson(Map<String, dynamic> json) => AdminRoadblock(
    id: _numToInt(json['id']),
    imageUrl: json['imageUrl'] as String?,
    linkType: AdminBannerLinkType.fromApi(json['linkType'] as String?),
    linkUrl: json['linkUrl'] as String?,
    categoryId: json['categoryId'] == null
        ? null
        : _numToInt(json['categoryId']),
    categoryName: json['categoryName'] as String?,
    productId: json['productId'] == null ? null : _numToInt(json['productId']),
    productName: json['productName'] as String?,
    vendorId: json['vendorId'] == null ? null : _numToInt(json['vendorId']),
    vendorName: json['vendorName'] as String?,
    sortOrder: _numToInt(json['sortOrder']),
    isActive: json['isActive'] as bool? ?? true,
    areas: (json['areas'] as List<dynamic>? ?? const [])
        .map((e) => AdminAreaOption.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

const Map<String, String> kBannerSiteKeys = {
  'foodstore': 'Food Store',
  'buildstore': 'Build Store',
  'store': 'General Store',
  'services': 'Services',
};

/// A pincode the storefront delivers to (backend `ServiceablePincode` via
/// `/api/v1/admin/service-areas`). Orders/addresses outside this allowlist
/// are rejected — see CheckoutService/AccountService on the API side.
class AdminServiceablePincode {
  final int id;
  String pincode;
  String town;
  String? district;
  String? postalDivision;
  bool active;
  // Which Area (see AdminArea) this pincode belongs to — drives which
  // customers see which vendors (see ServiceAreaService.ResolveAreaAsync on
  // the backend). Null = serviceable (orders/addresses still allowed) but
  // not yet linked to an Area, so it won't resolve any area-scoped data.
  int? areaId;
  String? areaName;

  AdminServiceablePincode({
    required this.id,
    required this.pincode,
    required this.town,
    this.district,
    this.postalDivision,
    required this.active,
    this.areaId,
    this.areaName,
  });

  factory AdminServiceablePincode.fromJson(Map<String, dynamic> json) =>
      AdminServiceablePincode(
        id: _numToInt(json['id']),
        pincode: json['pincode'] as String? ?? '',
        town: json['town'] as String? ?? '',
        district: json['district'] as String?,
        postalDivision: json['postalDivision'] as String?,
        active: json['isActive'] as bool? ?? true,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
      );
}

/// A delivery Area (backend `Area` via `/api/v1/admin/areas`) — the
/// top-level zone concept a vendor is assigned to (see AdminVendor.areas /
/// vendor_areas) and a customer picks at signup (see the customer-facing
/// AreaSelectionScreen). Distinct from [AdminServiceablePincode], which is
/// the older pincode allowlist — pincodes now optionally link to an Area
/// (see [AdminServiceablePincode.areaId]), but the two are separate
/// concepts and separate admin screens.
class AdminArea {
  final int id;
  String name;
  String? nameTe;
  bool active;
  int sortOrder;
  final int vendorCount;
  final int pincodeCount;

  AdminArea({
    required this.id,
    required this.name,
    this.nameTe,
    required this.active,
    this.sortOrder = 0,
    this.vendorCount = 0,
    this.pincodeCount = 0,
  });

  factory AdminArea.fromJson(Map<String, dynamic> json) => AdminArea(
    id: _numToInt(json['id']),
    name: json['name'] as String? ?? '',
    nameTe: json['nameTe'] as String?,
    active: json['active'] as bool? ?? true,
    sortOrder: _numToInt(json['sortOrder']),
    vendorCount: _numToInt(json['vendorCount']),
    pincodeCount: _numToInt(json['pincodeCount']),
  );
}

/// Lean Area entry for pickers (vendor form, service-area pincode form,
/// extra charges/delivery types/preorder/banners/roadblock) — see
/// AdminAreasController.Lookup on the backend.
class AdminAreaOption {
  final int id;
  final String name;
  final String? nameTe;
  final bool active;

  const AdminAreaOption({
    required this.id,
    required this.name,
    this.nameTe,
    required this.active,
  });

  factory AdminAreaOption.fromJson(Map<String, dynamic> json) =>
      AdminAreaOption(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        nameTe: json['nameTe'] as String?,
        active: json['active'] as bool? ?? true,
      );
}

/// Admin-configurable policy for the customer-facing Area Selection screen
/// — backend `AreaSelectionSettingsService` via
/// `/api/v1/admin/settings/area-selection`. See
/// `Controllers/AreasController.cs`'s `Gate` endpoint on the API side for
/// how the app actually reads this.
class AdminAreaSelectionSettings {
  bool enabled;
  int? defaultAreaId;
  String? defaultAreaName;
  bool showToNewUsers;
  bool showToExistingUsers;

  AdminAreaSelectionSettings({
    required this.enabled,
    this.defaultAreaId,
    this.defaultAreaName,
    required this.showToNewUsers,
    required this.showToExistingUsers,
  });

  factory AdminAreaSelectionSettings.fromJson(Map<String, dynamic> json) =>
      AdminAreaSelectionSettings(
        enabled: json['enabled'] as bool? ?? true,
        defaultAreaId: json['defaultAreaId'] == null
            ? null
            : _numToInt(json['defaultAreaId']),
        defaultAreaName: json['defaultAreaName'] as String?,
        showToNewUsers: json['showToNewUsers'] as bool? ?? true,
        showToExistingUsers: json['showToExistingUsers'] as bool? ?? false,
      );
}

/// An additional cart-wide charge (e.g. "Handling Charges", "Processing
/// Fee") — backend `ExtraCharge` via `/api/v1/admin/extra-charges`. Every
/// active charge applies to every customer's cart; see ExtraChargeService
/// on the API side for how chargeType/amount resolve to a rupee value.
class AdminExtraCharge {
  final int id;
  String name;
  String chargeType; // 'fixed' or 'percentage'
  double amount;
  int sortOrder;
  bool active;

  /// Null = applies to every cart (cart-wide). Set = only applies when the
  /// cart contains a product from this category or one of its subcategories.
  int? categoryId;
  String? categoryName;

  /// Null = applies in every area. Set = only applies for customers
  /// resolved to this Area.
  int? areaId;
  String? areaName;

  /// Null for a normal single add. Shared by every row created together via
  /// the "scope to several categories at once" bulk-add — purely a display
  /// grouping key (see backend `ExtraCharge.GroupId`); each row is still
  /// fully independent once created.
  final String? groupId;

  /// Null = no lower bound. Set = this charge only applies when the cart
  /// subtotal is at least this amount (e.g. a surcharge that only kicks in
  /// above ₹1000). See [maxCartValue] for the opposite bound; the two can
  /// be combined to scope a charge to a value range.
  double? minCartValue;

  /// Null = no upper bound. Set = this charge only applies when the cart
  /// subtotal is at most this amount (e.g. a small-order fee below ₹1000).
  double? maxCartValue;

  AdminExtraCharge({
    required this.id,
    required this.name,
    required this.chargeType,
    required this.amount,
    required this.sortOrder,
    required this.active,
    this.categoryId,
    this.categoryName,
    this.areaId,
    this.areaName,
    this.groupId,
    this.minCartValue,
    this.maxCartValue,
  });

  bool get isPercentage => chargeType == 'percentage';
  bool get isCategoryScoped => categoryId != null;
  bool get hasCartValueRange => minCartValue != null || maxCartValue != null;

  /// Human-readable summary of the threshold, e.g. "Above ₹1000",
  /// "Below ₹500", or "₹500 – ₹1000". Null when unbounded.
  String? get cartValueRangeLabel {
    String fmt(double v) =>
        v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();
    if (minCartValue != null && maxCartValue != null) {
      return 'Cart ₹${fmt(minCartValue!)} – ₹${fmt(maxCartValue!)}';
    } else if (minCartValue != null) {
      return 'Cart above ₹${fmt(minCartValue!)}';
    } else if (maxCartValue != null) {
      return 'Cart below ₹${fmt(maxCartValue!)}';
    }
    return null;
  }

  factory AdminExtraCharge.fromJson(Map<String, dynamic> json) =>
      AdminExtraCharge(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        chargeType: json['chargeType'] as String? ?? 'fixed',
        amount: _numToDouble(json['amount']),
        sortOrder: _numToInt(json['sortOrder']),
        active: json['isActive'] as bool? ?? true,
        categoryId: json['categoryId'] == null
            ? null
            : _numToInt(json['categoryId']),
        categoryName: json['categoryName'] as String?,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
        groupId: json['groupId'] as String?,
        minCartValue: json['minCartValue'] == null
            ? null
            : _numToDouble(json['minCartValue']),
        maxCartValue: json['maxCartValue'] == null
            ? null
            : _numToDouble(json['maxCartValue']),
      );
}

/// A minimum cart order value scoped to one Area — backend
/// `MinimumOrderRule` via `/api/v1/admin/settings/min-order/rules`. Replaces
/// the old single global `sales.checkout.minimum_order_value` core_config
/// value (still readable/writable for the default area via the legacy
/// `getMinimumOrderValue`/`setMinimumOrderValue` endpoints, kept for
/// backward compatibility).
class AdminMinOrderRule {
  final int id;
  double minimumOrderValue;
  bool active;

  /// Null = applies in every area that has no more specific rule of its
  /// own. Set = only applies for customers resolved to this Area.
  int? areaId;
  String? areaName;

  /// "regular" (default) or "preorder" — an area can have one of each, so
  /// preorder checkout can enforce a different minimum than regular
  /// checkout. See MinimumOrderRule.ScopeType on the backend.
  String scopeType;

  AdminMinOrderRule({
    required this.id,
    required this.minimumOrderValue,
    required this.active,
    this.areaId,
    this.areaName,
    this.scopeType = 'regular',
  });

  bool get isPreorder => scopeType == 'preorder';

  factory AdminMinOrderRule.fromJson(Map<String, dynamic> json) =>
      AdminMinOrderRule(
        id: _numToInt(json['id']),
        minimumOrderValue: _numToDouble(json['minimumOrderValue']),
        active: json['isActive'] as bool? ?? true,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
        scopeType: json['scopeType'] as String? ?? 'regular',
      );
}

/// How many days after delivery a refund can still be requested, scoped to
/// one Area — backend `RefundWindowRule` via
/// `/api/v1/admin/settings/refund-window/rules`. Replaces the old single
/// global value (still readable/writable for the default area via the
/// legacy `getRefundWindowDays`/`setRefundWindowDays` endpoints, kept for
/// backward compatibility).
class AdminRefundWindowRule {
  final int id;
  int windowDays;
  bool active;

  /// Null = applies in every area that has no more specific rule of its
  /// own. Set = only applies for orders whose customer resolved to this Area.
  int? areaId;
  String? areaName;

  AdminRefundWindowRule({
    required this.id,
    required this.windowDays,
    required this.active,
    this.areaId,
    this.areaName,
  });

  factory AdminRefundWindowRule.fromJson(Map<String, dynamic> json) =>
      AdminRefundWindowRule(
        id: _numToInt(json['id']),
        windowDays: _numToInt(json['windowDays']),
        active: json['isActive'] as bool? ?? true,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
      );
}

/// Which payment methods (COD / online) are offered at checkout, scoped to
/// one Area — backend `PaymentMethodRule` via
/// `/api/v1/admin/settings/payment/methods/rules`. Replaces the old single
/// global toggle (still readable/writable for the default area via the
/// legacy `getPaymentMethodSettings`/`setPaymentMethodSettings` endpoints,
/// kept for backward compatibility). Razorpay credentials stay global — see
/// AdminApiService.getRazorpayKeyStatus/setRazorpayKeys, unaffected by area.
class AdminPaymentMethodRule {
  final int id;
  bool codEnabled;
  bool onlineEnabled;
  bool active;

  /// Whether online payment is actually usable for this rule right now —
  /// true only when both [onlineEnabled] AND the global Razorpay
  /// credentials are configured.
  final bool onlineUsable;

  /// Null = applies in every area that has no more specific rule of its
  /// own. Set = only applies for customers resolved to this Area.
  int? areaId;
  String? areaName;

  AdminPaymentMethodRule({
    required this.id,
    required this.codEnabled,
    required this.onlineEnabled,
    required this.active,
    this.onlineUsable = false,
    this.areaId,
    this.areaName,
  });

  factory AdminPaymentMethodRule.fromJson(Map<String, dynamic> json) =>
      AdminPaymentMethodRule(
        id: _numToInt(json['id']),
        codEnabled: json['codEnabled'] as bool? ?? true,
        onlineEnabled: json['onlineEnabled'] as bool? ?? false,
        onlineUsable: json['onlineUsable'] as bool? ?? false,
        active: json['isActive'] as bool? ?? true,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
      );
}

/// A per-category price override for a delivery tier — backend
/// `DeliveryTypeCategoryPrice` via
/// `/api/v1/admin/delivery-types/{deliveryTypeId}/category-prices`. See
/// AdminDeliveryType for the tier this belongs to.
class AdminDeliveryTypeCategoryPrice {
  final int id;
  final int deliveryTypeId;
  int categoryId;
  String? categoryName;
  double price;
  bool active;

  /// Null for a normal single add. Shared by every row created together via
  /// the "scope to several categories at once" bulk-add — purely a display
  /// grouping key (see backend `DeliveryTypeCategoryPrice.GroupId`); each
  /// row is still fully independent once created.
  final String? groupId;

  AdminDeliveryTypeCategoryPrice({
    required this.id,
    required this.deliveryTypeId,
    required this.categoryId,
    this.categoryName,
    required this.price,
    required this.active,
    this.groupId,
  });

  factory AdminDeliveryTypeCategoryPrice.fromJson(Map<String, dynamic> json) =>
      AdminDeliveryTypeCategoryPrice(
        id: _numToInt(json['id']),
        deliveryTypeId: _numToInt(json['deliveryTypeId']),
        categoryId: _numToInt(json['categoryId']),
        categoryName: json['categoryName'] as String?,
        price: _numToDouble(json['price']),
        active: json['isActive'] as bool? ?? true,
        groupId: json['groupId'] as String?,
      );
}

/// A delivery/shipping tier (e.g. "Express Delivery") — backend
/// `DeliveryType` via `/api/v1/admin/delivery-types`. When a cart spans
/// categories with different price overrides for this tier, the highest
/// applicable rate is what's actually charged — see DeliveryChargeService
/// on the API side.
class AdminDeliveryType {
  final int id;
  String code;
  String name;
  String? description;
  double price;
  int deliveryHours;
  int sortOrder;
  bool active;
  // Null = this tier is offered in every area. Set = only offered for
  // customers resolved to this Area (e.g. "Express" not available
  // everywhere).
  int? areaId;
  String? areaName;
  List<AdminDeliveryTypeCategoryPrice> categoryPrices;

  AdminDeliveryType({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    required this.price,
    required this.deliveryHours,
    required this.sortOrder,
    required this.active,
    this.areaId,
    this.areaName,
    this.categoryPrices = const [],
  });

  bool get hasCategoryPrices => categoryPrices.isNotEmpty;

  factory AdminDeliveryType.fromJson(Map<String, dynamic> json) =>
      AdminDeliveryType(
        id: _numToInt(json['id']),
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String?,
        price: _numToDouble(json['price']),
        deliveryHours: _numToInt(json['deliveryHours']),
        sortOrder: _numToInt(json['sortOrder']),
        active: json['isActive'] as bool? ?? true,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
        categoryPrices: (json['categoryPrices'] as List<dynamic>? ?? const [])
            .map(
              (e) => AdminDeliveryTypeCategoryPrice.fromJson(
                e as Map<String, dynamic>,
              ),
            )
            .toList(),
      );
}

/// A delivery time-of-day window (e.g. "9 AM - 12 PM") owned by one
/// PreorderRule — backend `PreorderSlot` via
/// `/api/v1/admin/preorder/rules/{ruleId}/slots`.
class AdminPreorderSlot {
  final int id;
  final int preorderRuleId;
  String label;
  String startTime; // "HH:mm"
  String endTime;
  int sortOrder;
  bool active;

  AdminPreorderSlot({
    required this.id,
    required this.preorderRuleId,
    required this.label,
    required this.startTime,
    required this.endTime,
    required this.sortOrder,
    required this.active,
  });

  factory AdminPreorderSlot.fromJson(Map<String, dynamic> json) =>
      AdminPreorderSlot(
        id: _numToInt(json['id']),
        preorderRuleId: _numToInt(json['preorderRuleId']),
        label: json['label'] as String? ?? '',
        startTime: json['startTime'] as String? ?? '',
        endTime: json['endTime'] as String? ?? '',
        sortOrder: _numToInt(json['sortOrder']),
        active: json['isActive'] as bool? ?? true,
      );
}

/// One category narrowing filter within a vendor-scoped preorder rule —
/// backend `vendorCategoryFilters` entry. Only ever populated when the
/// owning rule's scopeType is "vendor"; empty means the rule applies to the
/// vendor's whole catalog rather than being narrowed to specific categories.
class AdminPreorderCategoryFilter {
  final int categoryId;
  final String? categoryName;
  const AdminPreorderCategoryFilter({
    required this.categoryId,
    this.categoryName,
  });

  factory AdminPreorderCategoryFilter.fromJson(Map<String, dynamic> json) =>
      AdminPreorderCategoryFilter(
        categoryId: _numToInt(json['categoryId']),
        categoryName: json['categoryName'] as String?,
      );
}

/// One product narrowing filter within a vendor-scoped preorder rule —
/// backend `vendorProductFilters` entry. Only ever populated when the
/// owning rule's scopeType is "vendor"; empty means the rule applies to the
/// vendor's whole catalog rather than being narrowed to specific products.
class AdminPreorderProductFilter {
  final int productId;
  final String? productName;
  const AdminPreorderProductFilter({required this.productId, this.productName});

  factory AdminPreorderProductFilter.fromJson(Map<String, dynamic> json) =>
      AdminPreorderProductFilter(
        productId: _numToInt(json['productId']),
        productName: json['productName'] as String?,
      );
}

/// Marks a product/vendor/category/location (or the whole catalog) as under
/// preorder — backend `PreorderRule` via `/api/v1/admin/preorder/rules`.
/// When more than one rule could apply to the same product, the most
/// specific scope wins: Product > Vendor > Category > Location > Global —
/// see PreorderService.ResolveAsync on the API side.
class AdminPreorderRule {
  final int id;
  String scopeType; // "global" | "location" | "category" | "vendor" | "product"
  int? productId;
  String? productName;
  int? vendorId;
  String? vendorName;
  int? categoryId;
  String? categoryName;
  String? pincode;
  String? town;
  // Preferred alternative to pincode for "location" scope going forward —
  // set means it's what actually matches at resolve time (see
  // PreorderService.ResolveAsync on the backend); pincode is the legacy
  // fallback for rules created before Areas existed.
  int? areaId;
  String? areaName;
  bool active;
  int? windowDays;
  int? minLeadHours;
  String? note;
  List<AdminPreorderSlot> slots;

  /// Null for a normal single rule. Shared by every rule created together
  /// via a "scope to several products/categories at once" bulk-add — purely
  /// a display grouping key (same convention as
  /// [AdminDeliveryTypeCategoryPrice.groupId]); each rule is still fully
  /// independent once created.
  final String? groupId;

  /// Optional narrowing filters, valid only when [scopeType] == "vendor" —
  /// empty/omitted means the rule applies to the vendor's whole catalog
  /// (today's behavior). Never populated for any other scope.
  List<AdminPreorderCategoryFilter> vendorCategoryFilters;
  List<AdminPreorderProductFilter> vendorProductFilters;

  AdminPreorderRule({
    required this.id,
    required this.scopeType,
    this.productId,
    this.productName,
    this.vendorId,
    this.vendorName,
    this.categoryId,
    this.categoryName,
    this.pincode,
    this.town,
    this.areaId,
    this.areaName,
    required this.active,
    this.windowDays,
    this.minLeadHours,
    this.note,
    this.slots = const [],
    this.groupId,
    this.vendorCategoryFilters = const [],
    this.vendorProductFilters = const [],
  });

  bool get hasSlots => slots.isNotEmpty;

  /// Human-readable label for whatever this rule targets, for list rows.
  String get targetLabel {
    switch (scopeType) {
      case 'product':
        return productName ?? 'Product #$productId';
      case 'vendor':
        return vendorName ?? 'Vendor #$vendorId';
      case 'category':
        return categoryName ?? 'Category #$categoryId';
      case 'location':
        if (areaId != null) return areaName ?? 'Area #$areaId';
        return town != null ? '$town ($pincode)' : (pincode ?? '');
      default:
        return 'Entire catalog';
    }
  }

  factory AdminPreorderRule.fromJson(Map<String, dynamic> json) =>
      AdminPreorderRule(
        id: _numToInt(json['id']),
        scopeType: json['scopeType'] as String? ?? 'global',
        productId: json['productId'] == null
            ? null
            : _numToInt(json['productId']),
        productName: json['productName'] as String?,
        vendorId: json['vendorId'] == null ? null : _numToInt(json['vendorId']),
        vendorName: json['vendorName'] as String?,
        categoryId: json['categoryId'] == null
            ? null
            : _numToInt(json['categoryId']),
        categoryName: json['categoryName'] as String?,
        pincode: json['pincode'] as String?,
        town: json['town'] as String?,
        areaId: json['areaId'] == null ? null : _numToInt(json['areaId']),
        areaName: json['areaName'] as String?,
        active: json['isActive'] as bool? ?? true,
        windowDays: json['windowDays'] == null
            ? null
            : _numToInt(json['windowDays']),
        minLeadHours: json['minLeadHours'] == null
            ? null
            : _numToInt(json['minLeadHours']),
        note: json['note'] as String?,
        slots: (json['slots'] as List<dynamic>? ?? const [])
            .map((e) => AdminPreorderSlot.fromJson(e as Map<String, dynamic>))
            .toList(),
        groupId: json['groupId'] as String?,
        vendorCategoryFilters:
            (json['vendorCategoryFilters'] as List<dynamic>? ?? const [])
                .map(
                  (e) => AdminPreorderCategoryFilter.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .toList(),
        vendorProductFilters:
            (json['vendorProductFilters'] as List<dynamic>? ?? const [])
                .map(
                  (e) => AdminPreorderProductFilter.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .toList(),
      );
}

class AdminCategory {
  final int id;
  final String name;
  final String slug;
  final String? description;
  bool active;
  final int vendorCount;
  final int productCount;
  final int? parentId;
  final String? parentName;
  String? logoUrl;
  String? bannerUrl;
  final String? nameTe;
  final String? descriptionTe;
  // Display order among sibling categories under the same parent — lower
  // sorts first. Mutable so the reorder screen can swap values in place
  // (same convention as AdminBanner.sortOrder).
  int position;
  // Area override, if any (empty = visible everywhere) — mutable so editing
  // it in place updates the list row without a full reload, same convention
  // as `active`/`position`.
  List<AdminAreaOption> areas;

  AdminCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.active,
    required this.vendorCount,
    required this.productCount,
    this.parentId,
    this.parentName,
    this.logoUrl,
    this.bannerUrl,
    this.nameTe,
    this.descriptionTe,
    this.position = 0,
    this.areas = const [],
  });

  AdminCategory copyWith({bool? active}) => AdminCategory(
    id: id,
    name: name,
    slug: slug,
    description: description,
    active: active ?? this.active,
    vendorCount: vendorCount,
    productCount: productCount,
    parentId: parentId,
    parentName: parentName,
    logoUrl: logoUrl,
    bannerUrl: bannerUrl,
    nameTe: nameTe,
    descriptionTe: descriptionTe,
    position: position,
    areas: areas,
  );

  factory AdminCategory.fromJson(Map<String, dynamic> json) => AdminCategory(
    id: _numToInt(json['id']),
    name: json['name'] as String? ?? '',
    slug: json['slug'] as String? ?? '',
    description: json['description'] as String?,
    active: json['active'] as bool? ?? false,
    vendorCount: _numToInt(json['vendorCount']),
    productCount: _numToInt(json['productCount']),
    parentId: json['parentId'] == null ? null : _numToInt(json['parentId']),
    parentName: json['parentName'] as String?,
    logoUrl: json['logoUrl'] as String?,
    bannerUrl: json['bannerUrl'] as String?,
    nameTe: json['nameTe'] as String?,
    descriptionTe: json['descriptionTe'] as String?,
    position: _numToInt(json['position']),
    areas: (json['areas'] as List<dynamic>? ?? const [])
        .map((e) => AdminAreaOption.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

// ─── RBAC (Roles & Permissions) ─────────────────────────────────────────

/// A staff role (Super Admin / Admin / Data Evaluator, or any custom role
/// created via the Roles screen) — backend `RoleDto`.
class AdminRole {
  final int id;
  final String name;
  final String slug;
  final String? description;
  final bool isSystem;
  final bool isActive;
  final int adminUserCount;
  // Null = global role (Super Admin, Admin, Data Evaluator). Any other role
  // is tenant-locked to exactly this Area.
  final int? areaId;
  final String? areaName;

  const AdminRole({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.isSystem,
    required this.isActive,
    required this.adminUserCount,
    this.areaId,
    this.areaName,
  });

  factory AdminRole.fromJson(Map<String, dynamic> json) => AdminRole(
    id: _numToInt(json['id']),
    name: json['name'] as String? ?? '',
    slug: json['slug'] as String? ?? '',
    description: json['description'] as String?,
    isSystem: json['isSystem'] as bool? ?? false,
    isActive: json['isActive'] as bool? ?? true,
    adminUserCount: _numToInt(json['adminUserCount']),
    areaId: json['areaId'] as int?,
    areaName: json['areaName'] as String?,
  );
}

/// One entry in the master feature catalog (backend `PermissionDto`) —
/// developer-owned, not user-editable; roles configure grants against it.
class AdminPermission {
  final String featureKey;
  final String label;
  final String section;

  const AdminPermission({
    required this.featureKey,
    required this.label,
    required this.section,
  });

  factory AdminPermission.fromJson(Map<String, dynamic> json) =>
      AdminPermission(
        featureKey: json['featureKey'] as String? ?? '',
        label: json['label'] as String? ?? '',
        section: json['section'] as String? ?? '',
      );
}

/// One row in the permission matrix — mutable so the Role form can toggle
/// Read/Write in place (backend `PermissionGrantDto`).
class AdminPermissionGrant {
  final String featureKey;
  final String label;
  final String section;
  bool canRead;
  bool canWrite;

  AdminPermissionGrant({
    required this.featureKey,
    required this.label,
    required this.section,
    required this.canRead,
    required this.canWrite,
  });

  factory AdminPermissionGrant.fromJson(Map<String, dynamic> json) =>
      AdminPermissionGrant(
        featureKey: json['featureKey'] as String? ?? '',
        label: json['label'] as String? ?? '',
        section: json['section'] as String? ?? '',
        canRead: json['canRead'] as bool? ?? false,
        canWrite: json['canWrite'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
    'featureKey': featureKey,
    'canRead': canRead,
    'canWrite': canWrite,
  };
}

/// Full role detail including its complete permission matrix (backend
/// `RoleDetailDto`) — every catalog feature is present even when ungranted.
class AdminRoleDetail {
  final int id;
  final String name;
  final String slug;
  final String? description;
  final bool isSystem;
  final bool isActive;
  final int? areaId;
  final String? areaName;
  final List<AdminPermissionGrant> permissions;

  const AdminRoleDetail({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.isSystem,
    required this.isActive,
    this.areaId,
    this.areaName,
    required this.permissions,
  });

  factory AdminRoleDetail.fromJson(Map<String, dynamic> json) =>
      AdminRoleDetail(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        slug: json['slug'] as String? ?? '',
        description: json['description'] as String?,
        isSystem: json['isSystem'] as bool? ?? false,
        isActive: json['isActive'] as bool? ?? true,
        areaId: json['areaId'] as int?,
        areaName: json['areaName'] as String?,
        permissions: (json['permissions'] as List<dynamic>? ?? const [])
            .map(
              (e) => AdminPermissionGrant.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
      );
}

/// A staff member — a customer with a `customer_admins` row + role (backend
/// `AdminUserDto`). Not a separate account type; any customer can be
/// promoted/demoted.
class AdminUser {
  final int customerId;
  final String name;
  final String email;
  final String phone;
  int roleId;
  String roleName;
  String roleSlug;
  // The role's Area (null = global role).
  int? areaId;
  String? areaName;

  AdminUser({
    required this.customerId,
    required this.name,
    required this.email,
    required this.phone,
    required this.roleId,
    required this.roleName,
    required this.roleSlug,
    this.areaId,
    this.areaName,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    customerId: _numToInt(json['customerId']),
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    roleId: _numToInt(json['roleId']),
    roleName: json['roleName'] as String? ?? '',
    roleSlug: json['roleSlug'] as String? ?? '',
    areaId: json['areaId'] as int?,
    areaName: json['areaName'] as String?,
  );
}
