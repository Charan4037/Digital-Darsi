import 'package:flutter/material.dart';

const Color kAdminPrimary = Color(0xFF4F46E5);
const Color kAdminSecondary = Color(0xFF6366F1);

enum AdminOrderStatus {
  pending, processing, shipped, completed, cancelled;

  String get label {
    switch (this) {
      case AdminOrderStatus.pending:    return 'Pending';
      case AdminOrderStatus.processing: return 'Processing';
      case AdminOrderStatus.shipped:    return 'Shipped';
      case AdminOrderStatus.completed:  return 'Completed';
      case AdminOrderStatus.cancelled:  return 'Cancelled';
    }
  }

  Color get color {
    switch (this) {
      case AdminOrderStatus.pending:    return const Color(0xFFF59E0B);
      case AdminOrderStatus.processing: return const Color(0xFF6366F1);
      case AdminOrderStatus.shipped:    return const Color(0xFF0EA5E9);
      case AdminOrderStatus.completed:  return const Color(0xFF10B981);
      case AdminOrderStatus.cancelled:  return const Color(0xFFE85C4B);
    }
  }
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
}

class AdminVendor {
  final int id;
  final String name;
  final String email;
  final String phone;
  final String city;
  final int products;
  final int orders;
  final double revenue;
  final double rating;
  bool active;
  final DateTime joinedAt;

  AdminVendor({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.city,
    required this.products,
    required this.orders,
    required this.revenue,
    required this.rating,
    required this.active,
    required this.joinedAt,
  });
}

class AdminProduct {
  final int id;
  final String sku;
  final String name;
  final double price;
  final double? specialPrice;
  final String categoryName;
  final String vendorName;
  final bool inStock;
  final int stockQty;
  final double avgRating;
  final int reviewsCount;
  bool active;

  AdminProduct({
    required this.id,
    required this.sku,
    required this.name,
    required this.price,
    this.specialPrice,
    required this.categoryName,
    required this.vendorName,
    required this.inStock,
    required this.stockQty,
    required this.avgRating,
    required this.reviewsCount,
    required this.active,
  });

  double get effectivePrice => specialPrice ?? price;
  int get discountPercent => specialPrice != null
      ? ((price - specialPrice!) / price * 100).round()
      : 0;
}

class AdminOrderItem {
  final String name;
  final int qty;
  final double price;

  const AdminOrderItem({required this.name, required this.qty, required this.price});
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
  final String deliveryAddress;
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
    required this.deliveryAddress,
    required this.items,
  });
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
}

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
}

class AdminCategory {
  final int id;
  final String name;
  final String slug;
  final String? description;
  bool active;
  final int vendorCount;
  final int productCount;

  AdminCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    required this.active,
    required this.vendorCount,
    required this.productCount,
  });

  AdminCategory copyWith({bool? active}) => AdminCategory(
        id: id,
        name: name,
        slug: slug,
        description: description,
        active: active ?? this.active,
        vendorCount: vendorCount,
        productCount: productCount,
      );
}

// ─── Mock Data ───────────────────────────────────────────────────────────────

final AdminStats kAdminStats = const AdminStats(
  totalVendors: 12,
  activeVendors: 9,
  totalProducts: 248,
  totalOrders: 1847,
  totalCustomers: 3240,
  totalRevenue: 1245000,
  monthRevenue: 182500,
  pendingOrders: 34,
);

final List<AdminVendor> kAdminVendors = [
  AdminVendor(id: 1, name: 'Digital Darsi Store', email: 'store@digitaldarsi.com', phone: '+91 98765 43210', city: 'Hyderabad', products: 24, orders: 147, revenue: 234500, rating: 4.3, active: true, joinedAt: DateTime(2024, 1, 15)),
  AdminVendor(id: 2, name: 'Sri Lakshmi Traders', email: 'lakshmi@traders.com', phone: '+91 87654 32109', city: 'Vijayawada', products: 18, orders: 203, revenue: 189000, rating: 4.1, active: true, joinedAt: DateTime(2024, 2, 20)),
  AdminVendor(id: 3, name: 'Andhra Fresh Foods', email: 'fresh@andhrafoods.com', phone: '+91 76543 21098', city: 'Visakhapatnam', products: 31, orders: 312, revenue: 456000, rating: 4.6, active: true, joinedAt: DateTime(2023, 11, 10)),
  AdminVendor(id: 4, name: 'Hyderabad Spices Co.', email: 'spices@hyd.com', phone: '+91 65432 10987', city: 'Hyderabad', products: 15, orders: 89, revenue: 98000, rating: 3.9, active: false, joinedAt: DateTime(2024, 3, 5)),
  AdminVendor(id: 5, name: 'Telugu Organics', email: 'organics@telugu.com', phone: '+91 54321 09876', city: 'Guntur', products: 22, orders: 178, revenue: 267000, rating: 4.4, active: true, joinedAt: DateTime(2023, 12, 20)),
  AdminVendor(id: 6, name: 'Naidu Textiles', email: 'naidu@textiles.com', phone: '+91 43210 98765', city: 'Tirupati', products: 40, orders: 521, revenue: 892000, rating: 4.7, active: true, joinedAt: DateTime(2023, 9, 1)),
];

final List<AdminProduct> kAdminProducts = [
  AdminProduct(id: 1, sku: 'DD-001', name: 'Telugu Grammar Book Vol.1', price: 299, specialPrice: 249, categoryName: 'Books & Education', vendorName: 'Digital Darsi Store', inStock: true, stockQty: 120, avgRating: 4.5, reviewsCount: 48, active: true),
  AdminProduct(id: 2, sku: 'DD-002', name: 'Telugu Writing Practice Set', price: 149, categoryName: 'Books & Education', vendorName: 'Digital Darsi Store', inStock: true, stockQty: 75, avgRating: 4.2, reviewsCount: 22, active: true),
  AdminProduct(id: 3, sku: 'AF-001', name: 'Organic Turmeric Powder 500g', price: 180, specialPrice: 150, categoryName: 'Food & Groceries', vendorName: 'Andhra Fresh Foods', inStock: true, stockQty: 200, avgRating: 4.8, reviewsCount: 91, active: true),
  AdminProduct(id: 4, sku: 'AF-002', name: 'Red Chilli Powder 1kg', price: 220, specialPrice: 190, categoryName: 'Food & Groceries', vendorName: 'Andhra Fresh Foods', inStock: true, stockQty: 150, avgRating: 4.6, reviewsCount: 67, active: true),
  AdminProduct(id: 5, sku: 'SL-001', name: 'Steel Dinner Set (6 pcs)', price: 850, specialPrice: 720, categoryName: 'Home & Kitchen', vendorName: 'Sri Lakshmi Traders', inStock: true, stockQty: 35, avgRating: 4.3, reviewsCount: 29, active: true),
  AdminProduct(id: 6, sku: 'HS-001', name: 'Garam Masala Blend 200g', price: 120, categoryName: 'Food & Groceries', vendorName: 'Hyderabad Spices Co.', inStock: false, stockQty: 0, avgRating: 4.1, reviewsCount: 14, active: false),
  AdminProduct(id: 7, sku: 'TO-001', name: 'Cold Pressed Coconut Oil 1L', price: 320, specialPrice: 280, categoryName: 'Health & Beauty', vendorName: 'Telugu Organics', inStock: true, stockQty: 88, avgRating: 4.7, reviewsCount: 53, active: true),
  AdminProduct(id: 8, sku: 'NT-001', name: 'Silk Cotton Saree - Blue', price: 1800, specialPrice: 1499, categoryName: 'Clothing & Fashion', vendorName: 'Naidu Textiles', inStock: true, stockQty: 12, avgRating: 4.9, reviewsCount: 38, active: true),
  AdminProduct(id: 9, sku: 'NT-002', name: 'Handloom Cotton Saree - Red', price: 1200, specialPrice: 999, categoryName: 'Clothing & Fashion', vendorName: 'Naidu Textiles', inStock: true, stockQty: 20, avgRating: 4.8, reviewsCount: 45, active: true),
  AdminProduct(id: 10, sku: 'TO-002', name: 'Neem Wood Comb Set', price: 199, specialPrice: 149, categoryName: 'Health & Beauty', vendorName: 'Telugu Organics', inStock: true, stockQty: 60, avgRating: 4.4, reviewsCount: 27, active: true),
];

final List<AdminOrder> kAdminOrders = [
  AdminOrder(id: 1, incrementId: '#ORD-10045', placedAt: DateTime(2026, 6, 20, 10, 30), status: AdminOrderStatus.pending, grandTotal: 748, itemsCount: 2, customerName: 'Rajesh Kumar', customerPhone: '+91 98765 43210', vendorName: 'Digital Darsi Store', paymentMethod: 'UPI', deliveryAddress: '12-3, MG Road, Hyderabad - 500001', items: [const AdminOrderItem(name: 'Telugu Grammar Book Vol.1', qty: 2, price: 249), const AdminOrderItem(name: 'Telugu Writing Practice Set', qty: 1, price: 149)]),
  AdminOrder(id: 2, incrementId: '#ORD-10044', placedAt: DateTime(2026, 6, 19, 14, 15), status: AdminOrderStatus.processing, grandTotal: 470, itemsCount: 3, customerName: 'Priya Sharma', customerPhone: '+91 87654 32109', vendorName: 'Andhra Fresh Foods', paymentMethod: 'Online Card', deliveryAddress: '45, Banjara Hills, Hyderabad - 500034', items: [const AdminOrderItem(name: 'Organic Turmeric Powder 500g', qty: 2, price: 150), const AdminOrderItem(name: 'Red Chilli Powder 1kg', qty: 1, price: 190)]),
  AdminOrder(id: 3, incrementId: '#ORD-10043', placedAt: DateTime(2026, 6, 18, 9, 0), status: AdminOrderStatus.shipped, grandTotal: 1499, itemsCount: 1, customerName: 'Lakshmi Devi', customerPhone: '+91 76543 21098', vendorName: 'Naidu Textiles', paymentMethod: 'COD', deliveryAddress: '7-1, Jubilee Hills, Hyderabad - 500033', items: [const AdminOrderItem(name: 'Silk Cotton Saree - Blue', qty: 1, price: 1499)]),
  AdminOrder(id: 4, incrementId: '#ORD-10042', placedAt: DateTime(2026, 6, 17, 16, 45), status: AdminOrderStatus.completed, grandTotal: 560, itemsCount: 2, customerName: 'Venkat Rao', customerPhone: '+91 65432 10987', vendorName: 'Telugu Organics', paymentMethod: 'UPI', deliveryAddress: '23-B, Kukatpally, Hyderabad - 500072', items: [const AdminOrderItem(name: 'Cold Pressed Coconut Oil 1L', qty: 1, price: 280), const AdminOrderItem(name: 'Neem Wood Comb Set', qty: 2, price: 149)]),
  AdminOrder(id: 5, incrementId: '#ORD-10041', placedAt: DateTime(2026, 6, 16, 11, 20), status: AdminOrderStatus.cancelled, grandTotal: 720, itemsCount: 1, customerName: 'Suresh Babu', customerPhone: '+91 54321 09876', vendorName: 'Sri Lakshmi Traders', paymentMethod: 'Online Card', deliveryAddress: '5-9, LB Nagar, Hyderabad - 500074', items: [const AdminOrderItem(name: 'Steel Dinner Set (6 pcs)', qty: 1, price: 720)]),
  AdminOrder(id: 6, incrementId: '#ORD-10040', placedAt: DateTime(2026, 6, 15, 8, 10), status: AdminOrderStatus.completed, grandTotal: 998, itemsCount: 2, customerName: 'Anitha Reddy', customerPhone: '+91 43210 98765', vendorName: 'Naidu Textiles', paymentMethod: 'UPI', deliveryAddress: '14, Kompally, Hyderabad - 500100', items: [const AdminOrderItem(name: 'Handloom Cotton Saree - Red', qty: 1, price: 999)]),
];

final List<AdminCustomer> kAdminCustomers = [
  AdminCustomer(id: 1, name: 'Rajesh Kumar', email: 'rajesh@email.com', phone: '+91 98765 43210', city: 'Hyderabad', orders: 12, totalSpent: 4500, joinedAt: DateTime(2024, 1, 10), active: true),
  AdminCustomer(id: 2, name: 'Priya Sharma', email: 'priya@email.com', phone: '+91 87654 32109', city: 'Vijayawada', orders: 8, totalSpent: 3200, joinedAt: DateTime(2024, 2, 15), active: true),
  AdminCustomer(id: 3, name: 'Lakshmi Devi', email: 'lakshmi@email.com', phone: '+91 76543 21098', city: 'Hyderabad', orders: 25, totalSpent: 18700, joinedAt: DateTime(2023, 8, 5), active: true),
  AdminCustomer(id: 4, name: 'Venkat Rao', email: 'venkat@email.com', phone: '+91 65432 10987', city: 'Guntur', orders: 5, totalSpent: 1800, joinedAt: DateTime(2024, 4, 20), active: true),
  AdminCustomer(id: 5, name: 'Suresh Babu', email: 'suresh@email.com', phone: '+91 54321 09876', city: 'Tirupati', orders: 3, totalSpent: 2100, joinedAt: DateTime(2024, 5, 1), active: false),
  AdminCustomer(id: 6, name: 'Anitha Reddy', email: 'anitha@email.com', phone: '+91 43210 98765', city: 'Hyderabad', orders: 18, totalSpent: 12400, joinedAt: DateTime(2023, 10, 12), active: true),
  AdminCustomer(id: 7, name: 'Mohan Krishna', email: 'mohan@email.com', phone: '+91 32109 87654', city: 'Visakhapatnam', orders: 7, totalSpent: 5600, joinedAt: DateTime(2024, 1, 28), active: true),
  AdminCustomer(id: 8, name: 'Sravani Nair', email: 'sravani@email.com', phone: '+91 21098 76543', city: 'Hyderabad', orders: 31, totalSpent: 24000, joinedAt: DateTime(2023, 6, 15), active: true),
];

final List<AdminTransaction> kAdminTransactions = [
  AdminTransaction(id: 1, orderId: '#ORD-10044', vendorName: 'Andhra Fresh Foods', date: DateTime(2026, 6, 19), amount: 423, isCredit: true, status: 'Settled', paymentMethod: 'UPI'),
  AdminTransaction(id: 2, orderId: '#ORD-10043', vendorName: 'Naidu Textiles', date: DateTime(2026, 6, 18), amount: 1349.1, isCredit: true, status: 'Pending', paymentMethod: 'COD'),
  AdminTransaction(id: 3, orderId: '#ORD-10042', vendorName: 'Telugu Organics', date: DateTime(2026, 6, 17), amount: 504, isCredit: true, status: 'Settled', paymentMethod: 'UPI'),
  AdminTransaction(id: 4, orderId: '#ORD-10041', vendorName: 'Sri Lakshmi Traders', date: DateTime(2026, 6, 16), amount: 720, isCredit: false, status: 'Refunded', paymentMethod: 'Online Card'),
  AdminTransaction(id: 5, orderId: '#ORD-10040', vendorName: 'Naidu Textiles', date: DateTime(2026, 6, 15), amount: 899.1, isCredit: true, status: 'Settled', paymentMethod: 'UPI'),
];

final List<AdminCategory> kAdminCategories = [
  AdminCategory(id: 1, name: 'Food & Groceries', slug: 'food-groceries', description: 'Fresh produce, packaged foods, spices and more', active: true, vendorCount: 5, productCount: 145),
  AdminCategory(id: 2, name: 'Books & Education', slug: 'books-education', description: 'Telugu language books, study materials', active: true, vendorCount: 2, productCount: 38),
  AdminCategory(id: 3, name: 'Clothing & Fashion', slug: 'clothing-fashion', description: 'Traditional and modern clothing', active: true, vendorCount: 4, productCount: 89),
  AdminCategory(id: 4, name: 'Home & Kitchen', slug: 'home-kitchen', description: 'Cookware, utensils, and home essentials', active: true, vendorCount: 3, productCount: 52),
  AdminCategory(id: 5, name: 'Health & Beauty', slug: 'health-beauty', description: 'Organic and natural health products', active: true, vendorCount: 3, productCount: 67),
  AdminCategory(id: 6, name: 'Electronics', slug: 'electronics', description: 'Gadgets and electronic accessories', active: false, vendorCount: 1, productCount: 12),
  AdminCategory(id: 7, name: 'Sports & Fitness', slug: 'sports-fitness', description: 'Sports equipment and fitness gear', active: true, vendorCount: 2, productCount: 28),
  AdminCategory(id: 8, name: 'Local Services', slug: 'local-services', description: 'Local vendor services and subscriptions', active: true, vendorCount: 4, productCount: 0),
];
