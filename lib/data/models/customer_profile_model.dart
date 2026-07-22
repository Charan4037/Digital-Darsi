class CustomerProfile {
  final int id;
  final String firstName;
  final String lastName;
  final String name;
  final String? email;
  final String? phone;
  final String? gender;
  final String? dateOfBirth;
  final String? image;
  final String? imageUrl;
  final bool isAdmin;

  const CustomerProfile({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.name,
    this.email,
    this.phone,
    this.gender,
    this.dateOfBirth,
    this.image,
    this.imageUrl,
    this.isAdmin = false,
  });

  factory CustomerProfile.fromJson(Map<String, dynamic> json) {
    final rawEmail = json['email'] as String?;
    final isRealEmail = rawEmail != null &&
        rawEmail.trim().isNotEmpty &&
        !rawEmail.contains('@digitaldarsi.local');
    return CustomerProfile(
      id: (json['id'] as num).toInt(),
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: isRealEmail ? rawEmail : null,
      phone: json['phone'] as String?,
      gender: json['gender'] as String?,
      dateOfBirth: json['date_of_birth'] as String?,
      image: json['image'] as String?,
      imageUrl: json['image_url'] as String?,
      isAdmin: json['is_admin'] as bool? ?? false,
    );
  }
}
