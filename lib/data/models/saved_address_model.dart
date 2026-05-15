import 'checkout_models.dart';

/// A customer's saved address (the persistent "address book" entry — not a
/// per-cart billing/shipping address). Sourced from
/// `GET /api/shop/customer-addresses`.
///
/// The C# controller serializes `address` as a JSON array (split by `\n`)
/// because Bagisto stores multi-line addresses in a single column. We re-join
/// the lines on read so the rest of the app can treat it as a single string.
class SavedAddress {
  final int id;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String address;
  final String city;
  final String state;
  final String country;
  final String postcode;
  final bool isDefault;

  const SavedAddress({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.address,
    required this.city,
    required this.state,
    required this.country,
    required this.postcode,
    required this.isDefault,
  });

  factory SavedAddress.fromJson(Map<String, dynamic> json) {
    final addressField = json['address'];
    final String addressLine;
    if (addressField is List) {
      addressLine = addressField
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .join('\n');
    } else {
      addressLine = (addressField ?? '').toString();
    }

    final dynamic def = json['default_address'] ?? json['defaultAddress'];
    final bool isDefault = def is bool
        ? def
        : def is num
            ? def.toInt() == 1
            : def?.toString() == '1' || def?.toString() == 'true';

    return SavedAddress(
      id: (json['id'] as num?)?.toInt() ?? 0,
      firstName: (json['first_name'] ?? json['firstName'] ?? '').toString(),
      lastName: (json['last_name'] ?? json['lastName'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      address: addressLine,
      city: (json['city'] ?? '').toString(),
      state: (json['state'] ?? '').toString(),
      country: (json['country'] ?? '').toString(),
      postcode: (json['postcode'] ?? '').toString(),
      isDefault: isDefault,
    );
  }

  String get fullName => '$firstName $lastName'.trim();

  /// One-line summary for list rows. Skips empty parts so we don't render
  /// stray commas when the API gives us a sparsely-filled address.
  String get singleLine {
    return [city, state, postcode, country]
        .where((s) => s.isNotEmpty)
        .join(', ');
  }

  /// Convert this saved address into the per-cart payload the checkout
  /// flow expects. The checkout step still needs to POST a copy of these
  /// fields because the customer-address row is decoupled from the cart's
  /// billing/shipping rows in the Bagisto schema.
  CheckoutAddressData toCheckoutAddressData({bool useForShipping = true}) {
    return CheckoutAddressData(
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      address: address,
      city: city,
      state: state,
      country: country.isEmpty ? 'IN' : country,
      postcode: postcode,
      useForShipping: useForShipping,
    );
  }

  SavedAddress copyWith({bool? isDefault}) {
    return SavedAddress(
      id: id,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      address: address,
      city: city,
      state: state,
      country: country,
      postcode: postcode,
      isDefault: isDefault ?? this.isDefault,
    );
  }
}

/// Request payload for `POST /api/shop/customer-address-add-updates` (create)
/// and `PUT /api/shop/customer-address-add-updates/{id}` (update). Field names
/// match the C# `AddressRequest` record — controller JSON binding is
/// case-insensitive but we use camelCase to match the project's convention.
class SavedAddressInput {
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String address;
  final String city;
  final String state;
  final String country;
  final String postcode;
  final bool defaultAddress;

  const SavedAddressInput({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.address,
    required this.city,
    required this.state,
    required this.country,
    required this.postcode,
    this.defaultAddress = false,
  });

  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'phone': phone,
        'address': address,
        'city': city,
        'state': state,
        'country': country.isEmpty ? 'IN' : country,
        'postcode': postcode,
        'defaultAddress': defaultAddress,
      };
}
