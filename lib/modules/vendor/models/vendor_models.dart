// Static vendor data models. All lists here use hardcoded demo data;
// replace with API calls when the backend is ready.

enum VendorOrderStatus {
  pending,
  processing,
  shipped,
  completed,
  cancelled;

  String get statusLabel {
    switch (this) {
      case VendorOrderStatus.pending:    return 'Pending';
      case VendorOrderStatus.processing: return 'Processing';
      case VendorOrderStatus.shipped:    return 'Shipped';
      case VendorOrderStatus.completed:  return 'Completed';
      case VendorOrderStatus.cancelled:  return 'Cancelled';
    }
  }
}

enum VendorTransactionType { credit, debit }

enum VendorTransactionStatus { settled, pending, failed }

class VendorStats {
  final int totalProducts;
  final int activeProducts;
  final int totalOrders;
  final int pendingOrders;
  final double totalRevenue;
  final double monthRevenue;
  final double avgRating;
  final int totalReviews;

  const VendorStats({
    required this.totalProducts,
    required this.activeProducts,
    required this.totalOrders,
    required this.pendingOrders,
    required this.totalRevenue,
    required this.monthRevenue,
    required this.avgRating,
    required this.totalReviews,
  });
}

class VendorProduct {
  final int id;
  final String sku;
  final String name;
  final String? description;
  final double price;
  final double? specialPrice;
  final String? image;
  final bool inStock;
  final int stockQty;
  final String categoryName;
  final double avgRating;
  final int reviewsCount;

  VendorProduct({
    required this.id,
    required this.sku,
    required this.name,
    this.description,
    required this.price,
    this.specialPrice,
    this.image,
    required this.inStock,
    required this.stockQty,
    required this.categoryName,
    this.avgRating = 0,
    this.reviewsCount = 0,
  });

  VendorProduct copyWith({
    String? name,
    String? description,
    double? price,
    double? specialPrice,
    bool? inStock,
    int? stockQty,
    String? categoryName,
  }) {
    return VendorProduct(
      id: id,
      sku: sku,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      specialPrice: specialPrice ?? this.specialPrice,
      image: image,
      inStock: inStock ?? this.inStock,
      stockQty: stockQty ?? this.stockQty,
      categoryName: categoryName ?? this.categoryName,
      avgRating: avgRating,
      reviewsCount: reviewsCount,
    );
  }

  double get effectivePrice =>
      (specialPrice != null && specialPrice! > 0) ? specialPrice! : price;

  int get discountPercent {
    if (specialPrice == null || specialPrice == 0 || price == 0) return 0;
    return (((price - specialPrice!) / price) * 100).round();
  }
}

class VendorOrderItem {
  final String name;
  final int qty;
  final double price;
  final String? image;

  const VendorOrderItem({
    required this.name,
    required this.qty,
    required this.price,
    this.image,
  });
}

class VendorOrder {
  final int id;
  final String incrementId;
  final DateTime placedAt;
  final VendorOrderStatus status;
  final double grandTotal;
  final int itemsCount;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final String paymentMethod;
  final String shippingMethod;
  final List<VendorOrderItem> items;

  const VendorOrder({
    required this.id,
    required this.incrementId,
    required this.placedAt,
    required this.status,
    required this.grandTotal,
    required this.itemsCount,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddress,
    required this.paymentMethod,
    required this.shippingMethod,
    required this.items,
  });

}

class VendorTransaction {
  final int id;
  final String orderId;
  final DateTime date;
  final double amount;
  final VendorTransactionType type;
  final VendorTransactionStatus status;
  final String paymentMethod;
  final String? note;

  const VendorTransaction({
    required this.id,
    required this.orderId,
    required this.date,
    required this.amount,
    required this.type,
    required this.status,
    required this.paymentMethod,
    this.note,
  });
}

class VendorCategory {
  final int id;
  final String name;
  final String slug;
  final String? description;
  final bool active;
  final int productCount;

  VendorCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.active,
    required this.productCount,
  });

  VendorCategory copyWith({
    String? name,
    String? slug,
    String? description,
    bool? active,
  }) {
    return VendorCategory(
      id: id,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      description: description ?? this.description,
      active: active ?? this.active,
      productCount: productCount,
    );
  }
}

class VendorStore {
  final int id;
  final String storeName;
  final String ownerName;
  final String? description;
  final String? phone;
  final String? email;
  final String? address;
  final String? logoUrl;
  final bool isActive;

  const VendorStore({
    required this.id,
    required this.storeName,
    required this.ownerName,
    this.description,
    this.phone,
    this.email,
    this.address,
    this.logoUrl,
    required this.isActive,
  });

  VendorStore copyWith({
    String? storeName,
    String? ownerName,
    String? description,
    String? phone,
    String? email,
    String? address,
    bool? isActive,
  }) {
    return VendorStore(
      id: id,
      storeName: storeName ?? this.storeName,
      ownerName: ownerName ?? this.ownerName,
      description: description ?? this.description,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      logoUrl: logoUrl,
      isActive: isActive ?? this.isActive,
    );
  }
}

// ── Static demo data ──────────────────────────────────────────────────────────

const kVendorStore = VendorStore(
  id: 1,
  storeName: 'Digital Darsi Store',
  ownerName: 'Ravi Kumar',
  description: 'Your one-stop shop for fresh organic grains, oils, spices and more — sourced directly from local farmers.',
  phone: '+91 98765 43210',
  email: 'store@digitaldarsi.in',
  address: 'Plot 5, Jubilee Hills, Hyderabad, Telangana 500033',
  isActive: true,
);

const kVendorStats = VendorStats(
  totalProducts: 24,
  activeProducts: 18,
  totalOrders: 147,
  pendingOrders: 8,
  totalRevenue: 234500,
  monthRevenue: 18750,
  avgRating: 4.3,
  totalReviews: 89,
);

final kVendorCategories = <VendorCategory>[
  VendorCategory(id: 1, name: 'Grains & Cereals', slug: 'grains-cereals', description: 'Rice, wheat, millets and more', active: true, productCount: 5),
  VendorCategory(id: 2, name: 'Oils & Ghee', slug: 'oils-ghee', description: 'Cold-pressed oils and pure ghee', active: true, productCount: 3),
  VendorCategory(id: 3, name: 'Spices', slug: 'spices', description: 'Whole and ground spices', active: true, productCount: 8),
  VendorCategory(id: 4, name: 'Pulses & Lentils', slug: 'pulses-lentils', description: 'Dals, beans and legumes', active: true, productCount: 4),
  VendorCategory(id: 5, name: 'Flours & Mixes', slug: 'flours-mixes', description: 'Wheat, rice and specialty flours', active: false, productCount: 4),
];

final kVendorProducts = <VendorProduct>[
  VendorProduct(id: 1, sku: 'DD-001', name: 'Organic Basmati Rice 1kg', description: 'Premium long-grain basmati rice, naturally aged.', price: 180, specialPrice: 150, inStock: true, stockQty: 45, categoryName: 'Grains & Cereals', avgRating: 4.5, reviewsCount: 23),
  VendorProduct(id: 2, sku: 'DD-002', name: 'Cold Pressed Coconut Oil 500ml', description: 'Wood-pressed, unrefined coconut oil.', price: 320, specialPrice: 280, inStock: true, stockQty: 12, categoryName: 'Oils & Ghee', avgRating: 4.2, reviewsCount: 15),
  VendorProduct(id: 3, sku: 'DD-003', name: 'Turmeric Powder 100g', description: 'Pure haldi powder with high curcumin content.', price: 80, specialPrice: 65, inStock: true, stockQty: 78, categoryName: 'Spices', avgRating: 4.8, reviewsCount: 41),
  VendorProduct(id: 4, sku: 'DD-004', name: 'Red Lentils (Masoor Dal) 500g', description: 'Split red lentils, quick cooking variety.', price: 120, inStock: false, stockQty: 0, categoryName: 'Pulses & Lentils', avgRating: 4.0, reviewsCount: 8),
  VendorProduct(id: 5, sku: 'DD-005', name: 'Whole Wheat Flour 2kg', description: 'Stone-ground atta for rotis and parathas.', price: 140, specialPrice: 120, inStock: true, stockQty: 30, categoryName: 'Flours & Mixes', avgRating: 4.3, reviewsCount: 19),
  VendorProduct(id: 6, sku: 'DD-006', name: 'Black Mustard Seeds 200g', description: 'Whole mustard seeds for tempering.', price: 60, inStock: true, stockQty: 90, categoryName: 'Spices', avgRating: 4.6, reviewsCount: 12),
  VendorProduct(id: 7, sku: 'DD-007', name: 'Pure Cow Ghee 500ml', description: 'A2 cow milk ghee, slow-cooked in small batches.', price: 680, specialPrice: 620, inStock: true, stockQty: 8, categoryName: 'Oils & Ghee', avgRating: 4.9, reviewsCount: 34),
  VendorProduct(id: 8, sku: 'DD-008', name: 'Sona Masoori Rice 5kg', description: 'Lightweight, low-starch rice for everyday cooking.', price: 340, specialPrice: 300, inStock: true, stockQty: 22, categoryName: 'Grains & Cereals', avgRating: 4.4, reviewsCount: 28),
];

final kVendorOrders = <VendorOrder>[
  VendorOrder(
    id: 101, incrementId: '#DD10145',
    placedAt: DateTime(2026, 6, 15, 10, 30),
    status: VendorOrderStatus.pending, grandTotal: 450, itemsCount: 3,
    customerName: 'Rajesh Kumar', customerPhone: '+91 98765 43210',
    deliveryAddress: 'Plot 12, Jubilee Hills, Hyderabad, Telangana 500033',
    paymentMethod: 'Razorpay', shippingMethod: 'Standard Delivery',
    items: [
      const VendorOrderItem(name: 'Organic Basmati Rice 1kg', qty: 2, price: 150),
      const VendorOrderItem(name: 'Turmeric Powder 100g', qty: 1, price: 65),
    ],
  ),
  VendorOrder(
    id: 100, incrementId: '#DD10144',
    placedAt: DateTime(2026, 6, 14, 14, 15),
    status: VendorOrderStatus.processing, grandTotal: 780, itemsCount: 5,
    customerName: 'Priya Sharma', customerPhone: '+91 87654 32109',
    deliveryAddress: '23 MG Road, Secunderabad, Telangana 500003',
    paymentMethod: 'COD', shippingMethod: 'Express Delivery',
    items: [
      const VendorOrderItem(name: 'Pure Cow Ghee 500ml', qty: 1, price: 620),
      const VendorOrderItem(name: 'Black Mustard Seeds 200g', qty: 2, price: 60),
      const VendorOrderItem(name: 'Turmeric Powder 100g', qty: 1, price: 65),
    ],
  ),
  VendorOrder(
    id: 99, incrementId: '#DD10143',
    placedAt: DateTime(2026, 6, 13, 9, 45),
    status: VendorOrderStatus.shipped, grandTotal: 230, itemsCount: 2,
    customerName: 'Arun Reddy', customerPhone: '+91 76543 21098',
    deliveryAddress: '5-1-2 Hanmakonda, Warangal, Telangana 506001',
    paymentMethod: 'Razorpay', shippingMethod: 'Standard Delivery',
    items: [
      const VendorOrderItem(name: 'Whole Wheat Flour 2kg', qty: 1, price: 120),
      const VendorOrderItem(name: 'Red Lentils 500g', qty: 1, price: 120),
    ],
  ),
  VendorOrder(
    id: 98, incrementId: '#DD10142',
    placedAt: DateTime(2026, 6, 12, 11, 0),
    status: VendorOrderStatus.completed, grandTotal: 1250, itemsCount: 8,
    customerName: 'Sunita Devi', customerPhone: '+91 65432 10987',
    deliveryAddress: '18 Gandhi Nagar, Vijayawada, Andhra Pradesh 520003',
    paymentMethod: 'Razorpay', shippingMethod: 'Express Delivery',
    items: [
      const VendorOrderItem(name: 'Sona Masoori Rice 5kg', qty: 2, price: 300),
      const VendorOrderItem(name: 'Cold Pressed Coconut Oil 500ml', qty: 2, price: 280),
      const VendorOrderItem(name: 'Turmeric Powder 100g', qty: 3, price: 65),
    ],
  ),
  VendorOrder(
    id: 97, incrementId: '#DD10141',
    placedAt: DateTime(2026, 6, 11, 16, 20),
    status: VendorOrderStatus.completed, grandTotal: 560, itemsCount: 4,
    customerName: 'Mohan Das', customerPhone: '+91 54321 09876',
    deliveryAddress: '9 Tirumala Bypass, Tirupati, Andhra Pradesh 517501',
    paymentMethod: 'COD', shippingMethod: 'Standard Delivery',
    items: [
      const VendorOrderItem(name: 'Organic Basmati Rice 1kg', qty: 2, price: 150),
      const VendorOrderItem(name: 'Pure Cow Ghee 500ml', qty: 1, price: 620),
    ],
  ),
  VendorOrder(
    id: 96, incrementId: '#DD10140',
    placedAt: DateTime(2026, 6, 10, 8, 0),
    status: VendorOrderStatus.cancelled, grandTotal: 340, itemsCount: 2,
    customerName: 'Lakshmi Bai', customerPhone: '+91 43210 98765',
    deliveryAddress: '77 Kurnool Road, Nandyal, Andhra Pradesh 518502',
    paymentMethod: 'Razorpay', shippingMethod: 'Standard Delivery',
    items: [
      const VendorOrderItem(name: 'Sona Masoori Rice 5kg', qty: 1, price: 300),
    ],
  ),
];

final kVendorTransactions = <VendorTransaction>[
  VendorTransaction(id: 1, orderId: '#DD10142', date: DateTime(2026, 6, 12), amount: 1250, type: VendorTransactionType.credit, status: VendorTransactionStatus.settled, paymentMethod: 'Razorpay'),
  VendorTransaction(id: 2, orderId: '#DD10141', date: DateTime(2026, 6, 11), amount: 560, type: VendorTransactionType.credit, status: VendorTransactionStatus.pending, paymentMethod: 'COD', note: 'Awaiting COD collection'),
  VendorTransaction(id: 3, orderId: '#DD10138', date: DateTime(2026, 6, 8), amount: 870, type: VendorTransactionType.credit, status: VendorTransactionStatus.settled, paymentMethod: 'Razorpay'),
  VendorTransaction(id: 4, orderId: '#DD10135', date: DateTime(2026, 6, 5), amount: 2100, type: VendorTransactionType.credit, status: VendorTransactionStatus.settled, paymentMethod: 'Razorpay'),
  VendorTransaction(id: 5, orderId: 'Refund', date: DateTime(2026, 6, 4), amount: 280, type: VendorTransactionType.debit, status: VendorTransactionStatus.settled, paymentMethod: 'Refund', note: 'Refund to customer #DD10132'),
  VendorTransaction(id: 6, orderId: '#DD10130', date: DateTime(2026, 6, 1), amount: 1650, type: VendorTransactionType.credit, status: VendorTransactionStatus.settled, paymentMethod: 'COD'),
  VendorTransaction(id: 7, orderId: '#DD10128', date: DateTime(2026, 5, 29), amount: 430, type: VendorTransactionType.credit, status: VendorTransactionStatus.settled, paymentMethod: 'Razorpay'),
  VendorTransaction(id: 8, orderId: '#DD10125', date: DateTime(2026, 5, 27), amount: 990, type: VendorTransactionType.credit, status: VendorTransactionStatus.settled, paymentMethod: 'Razorpay'),
];
