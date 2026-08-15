import 'package:flutter/material.dart';

// Deliberately not the stock Tailwind "indigo-600" every admin template
// ships with — a deep wine primary + warm bronze secondary reads as a
// considered, bespoke identity instead of a generic SaaS scaffold.
const Color kAdminPrimary = Color(0xFF7A2E3D);
const Color kAdminSecondary = Color(0xFF9C6B3F);

enum AdminOrderStatus {
  pending, processing, shipped, completed, cancelled, closed;

  String get label {
    switch (this) {
      case AdminOrderStatus.pending:    return 'Pending';
      case AdminOrderStatus.processing: return 'Processing';
      case AdminOrderStatus.shipped:    return 'Shipped';
      case AdminOrderStatus.completed:  return 'Completed';
      case AdminOrderStatus.cancelled:  return 'Cancelled';
      case AdminOrderStatus.closed:     return 'Refunded';
    }
  }

  Color get color {
    switch (this) {
      case AdminOrderStatus.pending:    return const Color(0xFFF59E0B);
      case AdminOrderStatus.processing: return const Color(0xFF9C6B3F);
      case AdminOrderStatus.shipped:    return const Color(0xFF0EA5E9);
      case AdminOrderStatus.completed:  return const Color(0xFF10B981);
      case AdminOrderStatus.cancelled:  return const Color(0xFFE85C4B);
      case AdminOrderStatus.closed:     return const Color(0xFF6B3550);
    }
  }

  /// Backend sends lowercase status strings (pending/processing/shipped/
  /// completed/cancelled, plus "closed" once a refund has been paid out and
  /// the order wrapped up — see AdminOrderController.ApplyApprovalEffects on
  /// the API side). Falls back to pending on anything unrecognized rather
  /// than throwing, so an unexpected string never crashes a screen.
  static AdminOrderStatus fromApi(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'processing': return AdminOrderStatus.processing;
      case 'shipped':    return AdminOrderStatus.shipped;
      case 'completed':  return AdminOrderStatus.completed;
      case 'cancelled':
      case 'canceled':   return AdminOrderStatus.cancelled;
      case 'closed':
      case 'refunded':   return AdminOrderStatus.closed;
      default:           return AdminOrderStatus.pending;
    }
  }

  String get apiValue => name;
}

double _numToDouble(dynamic v) => (v as num?)?.toDouble() ?? 0.0;
int _numToInt(dynamic v) => (v as num?)?.toInt() ?? 0;
DateTime _parseDate(dynamic v) =>
    DateTime.tryParse(v as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);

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

  static const empty = AdminPageMeta(total: 0, currentPage: 1, lastPage: 1, perPage: 20);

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

  factory AdminRecentVendor.fromJson(Map<String, dynamic> json) => AdminRecentVendor(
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

  const AdminRecentOrder({
    required this.id,
    required this.incrementId,
    required this.status,
    required this.grandTotal,
    required this.customerName,
    required this.vendorName,
  });

  factory AdminRecentOrder.fromJson(Map<String, dynamic> json) => AdminRecentOrder(
        id: _numToInt(json['id']),
        incrementId: json['incrementId'] as String? ?? '',
        status: AdminOrderStatus.fromApi(json['status'] as String?),
        grandTotal: _numToDouble(json['grandTotal']),
        customerName: json['customerName'] as String? ?? '',
        vendorName: json['vendorName'] as String? ?? '',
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

  factory AdminDashboardData.fromJson(Map<String, dynamic> json) => AdminDashboardData(
        stats: AdminStats.fromJson(json['stats'] as Map<String, dynamic>? ?? const {}),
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

  const AdminVendorOption({required this.id, required this.name, this.nameTe, required this.active});

  factory AdminVendorOption.fromJson(Map<String, dynamic> json) => AdminVendorOption(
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

  factory AdminVendorStats.fromJson(Map<String, dynamic> json) => AdminVendorStats(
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

  factory AdminRecentProduct.fromJson(Map<String, dynamic> json) => AdminRecentProduct(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        price: _numToDouble(json['price']),
        specialPrice: json['specialPrice'] == null ? null : _numToDouble(json['specialPrice']),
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
  });

  factory AdminVendorDetail.fromJson(Map<String, dynamic> json) => AdminVendorDetail(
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
        stats: AdminVendorStats.fromJson(json['stats'] as Map<String, dynamic>? ?? const {}),
        recentProducts: (json['recentProducts'] as List<dynamic>? ?? const [])
            .map((e) => AdminRecentProduct.fromJson(e as Map<String, dynamic>))
            .toList(),
        recentOrders: (json['recentOrders'] as List<dynamic>? ?? const [])
            .map((e) => AdminRecentOrder.fromJson(e as Map<String, dynamic>))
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
  });

  double get effectivePrice => specialPrice ?? price;
  int get discountPercent => specialPrice != null && specialPrice! > 0 && price > 0
      ? ((price - specialPrice!) / price * 100).round()
      : 0;

  factory AdminProduct.fromJson(Map<String, dynamic> json) => AdminProduct(
        id: _numToInt(json['id']),
        sku: json['sku'] as String? ?? '',
        name: json['name'] as String? ?? '',
        price: _numToDouble(json['price']),
        specialPrice: json['specialPrice'] == null ? null : _numToDouble(json['specialPrice']),
        categoryName: json['categoryName'] as String? ?? '',
        categoryId: json['categoryId'] == null ? null : _numToInt(json['categoryId']),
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

  factory AdminProductImage.fromJson(Map<String, dynamic> json) => AdminProductImage(
        id: _numToInt(json['id']),
        url: json['url'] as String?,
        position: _numToInt(json['position']),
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

  factory AdminProductVariant.fromJson(Map<String, dynamic> json) => AdminProductVariant(
        id: _numToInt(json['id']),
        value: json['value'] as String? ?? '',
        label: json['label'] as String? ?? '',
        price: _numToDouble(json['price']),
        specialPrice: json['specialPrice'] == null ? null : _numToDouble(json['specialPrice']),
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

  const AdminOrderItem({this.id, required this.name, required this.qty, this.qtyCanceled = 0, required this.price});

  int get remainingQty => qty - qtyCanceled;
  bool get isFullyCanceled => remainingQty <= 0;

  factory AdminOrderItem.fromJson(Map<String, dynamic> json) => AdminOrderItem(
        id: json['id'] == null ? null : _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        qty: _numToInt(json['qty']),
        qtyCanceled: _numToInt(json['qtyCanceled']),
        price: _numToDouble(json['price']),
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
        deliveredAt: json['deliveredAt'] == null ? null : _parseDate(json['deliveredAt']),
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

  factory AdminOrderExtraCharge.fromJson(Map<String, dynamic> json) => AdminOrderExtraCharge(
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

  factory AdminRefundItem.fromJson(Map<String, dynamic> json) => AdminRefundItem(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        sku: json['sku'] as String?,
        qty: _numToInt(json['qty']),
        price: _numToDouble(json['price']),
        total: _numToDouble(json['total']),
        orderItemId: json['order_item_id'] == null ? null : _numToInt(json['order_item_id']),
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

  AdminTransaction({
    required this.id,
    required this.orderId,
    required this.vendorName,
    required this.date,
    required this.amount,
    required this.isCredit,
    required this.status,
    required this.paymentMethod,
  });

  factory AdminTransaction.fromJson(Map<String, dynamic> json) => AdminTransaction(
        id: _numToInt(json['id']),
        orderId: json['orderId'] as String? ?? '',
        vendorName: json['vendorName'] as String? ?? '',
        date: _parseDate(json['date']),
        amount: _numToDouble(json['amount']),
        isCredit: json['isCredit'] as bool? ?? false,
        status: json['status'] as String? ?? '',
        paymentMethod: json['paymentMethod'] as String? ?? '',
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

  factory AdminVendorTransaction.fromJson(Map<String, dynamic> json) => AdminVendorTransaction(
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

  static const zero = AdminVendorTransactionSummary(totalSettled: 0, totalPending: 0, totalRefunds: 0);

  factory AdminVendorTransactionSummary.fromJson(Map<String, dynamic> json) => AdminVendorTransactionSummary(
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

  static const zero = AdminTransactionSummary(totalSettled: 0, totalPending: 0, totalRefunded: 0);

  factory AdminTransactionSummary.fromJson(Map<String, dynamic> json) => AdminTransactionSummary(
        totalSettled: _numToDouble(json['totalSettled']),
        totalPending: _numToDouble(json['totalPending']),
        totalRefunded: _numToDouble(json['totalRefunded']),
      );
}

/// Homepage promotional banner (backend `ScrapedBanner` via
/// `/api/v1/admin/banners`). `siteKey` is one of foodstore/buildstore/store/services
/// — the four top-level store home screens each carousel appears on.
class AdminBanner {
  final int id;
  String siteKey;
  String? imageUrl;
  String? title;
  String? subtitle;
  String? linkUrl;
  int sortOrder;

  AdminBanner({
    required this.id,
    required this.siteKey,
    this.imageUrl,
    this.title,
    this.subtitle,
    this.linkUrl,
    required this.sortOrder,
  });

  factory AdminBanner.fromJson(Map<String, dynamic> json) => AdminBanner(
        id: _numToInt(json['id']),
        siteKey: json['siteKey'] as String? ?? '',
        imageUrl: json['imageUrl'] as String?,
        title: json['title'] as String?,
        subtitle: json['subtitle'] as String?,
        linkUrl: json['linkUrl'] as String?,
        sortOrder: _numToInt(json['sortOrder']),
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

  AdminServiceablePincode({
    required this.id,
    required this.pincode,
    required this.town,
    this.district,
    this.postalDivision,
    required this.active,
  });

  factory AdminServiceablePincode.fromJson(Map<String, dynamic> json) => AdminServiceablePincode(
        id: _numToInt(json['id']),
        pincode: json['pincode'] as String? ?? '',
        town: json['town'] as String? ?? '',
        district: json['district'] as String?,
        postalDivision: json['postalDivision'] as String?,
        active: json['isActive'] as bool? ?? true,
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

  /// Null for a normal single add. Shared by every row created together via
  /// the "scope to several categories at once" bulk-add — purely a display
  /// grouping key (see backend `ExtraCharge.GroupId`); each row is still
  /// fully independent once created.
  final String? groupId;

  AdminExtraCharge({
    required this.id,
    required this.name,
    required this.chargeType,
    required this.amount,
    required this.sortOrder,
    required this.active,
    this.categoryId,
    this.categoryName,
    this.groupId,
  });

  bool get isPercentage => chargeType == 'percentage';
  bool get isCategoryScoped => categoryId != null;

  factory AdminExtraCharge.fromJson(Map<String, dynamic> json) => AdminExtraCharge(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        chargeType: json['chargeType'] as String? ?? 'fixed',
        amount: _numToDouble(json['amount']),
        sortOrder: _numToInt(json['sortOrder']),
        active: json['isActive'] as bool? ?? true,
        categoryId: json['categoryId'] == null ? null : _numToInt(json['categoryId']),
        categoryName: json['categoryName'] as String?,
        groupId: json['groupId'] as String?,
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

  factory AdminDeliveryTypeCategoryPrice.fromJson(Map<String, dynamic> json) => AdminDeliveryTypeCategoryPrice(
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
    this.categoryPrices = const [],
  });

  bool get hasCategoryPrices => categoryPrices.isNotEmpty;

  factory AdminDeliveryType.fromJson(Map<String, dynamic> json) => AdminDeliveryType(
        id: _numToInt(json['id']),
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String?,
        price: _numToDouble(json['price']),
        deliveryHours: _numToInt(json['deliveryHours']),
        sortOrder: _numToInt(json['sortOrder']),
        active: json['isActive'] as bool? ?? true,
        categoryPrices: (json['categoryPrices'] as List<dynamic>? ?? const [])
            .map((e) => AdminDeliveryTypeCategoryPrice.fromJson(e as Map<String, dynamic>))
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

  const AdminRole({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.isSystem,
    required this.isActive,
    required this.adminUserCount,
  });

  factory AdminRole.fromJson(Map<String, dynamic> json) => AdminRole(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        slug: json['slug'] as String? ?? '',
        description: json['description'] as String?,
        isSystem: json['isSystem'] as bool? ?? false,
        isActive: json['isActive'] as bool? ?? true,
        adminUserCount: _numToInt(json['adminUserCount']),
      );
}

/// One entry in the master feature catalog (backend `PermissionDto`) —
/// developer-owned, not user-editable; roles configure grants against it.
class AdminPermission {
  final String featureKey;
  final String label;
  final String section;

  const AdminPermission({required this.featureKey, required this.label, required this.section});

  factory AdminPermission.fromJson(Map<String, dynamic> json) => AdminPermission(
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

  factory AdminPermissionGrant.fromJson(Map<String, dynamic> json) => AdminPermissionGrant(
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
  final List<AdminPermissionGrant> permissions;

  const AdminRoleDetail({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.isSystem,
    required this.isActive,
    required this.permissions,
  });

  factory AdminRoleDetail.fromJson(Map<String, dynamic> json) => AdminRoleDetail(
        id: _numToInt(json['id']),
        name: json['name'] as String? ?? '',
        slug: json['slug'] as String? ?? '',
        description: json['description'] as String?,
        isSystem: json['isSystem'] as bool? ?? false,
        isActive: json['isActive'] as bool? ?? true,
        permissions: (json['permissions'] as List<dynamic>? ?? const [])
            .map((e) => AdminPermissionGrant.fromJson(e as Map<String, dynamic>))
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

  AdminUser({
    required this.customerId,
    required this.name,
    required this.email,
    required this.phone,
    required this.roleId,
    required this.roleName,
    required this.roleSlug,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
        customerId: _numToInt(json['customerId']),
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        roleId: _numToInt(json['roleId']),
        roleName: json['roleName'] as String? ?? '',
        roleSlug: json['roleSlug'] as String? ?? '',
      );
}
