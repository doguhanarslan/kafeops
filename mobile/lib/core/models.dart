enum Role {
  staff('Staff', 'Personel'),
  manager('Manager', 'Müdür'),
  owner('Owner', 'İşletme sahibi');

  const Role(this.api, this.label);
  final String api;
  final String label;

  static Role parse(String value) => values.firstWhere((r) => r.api == value);
}

enum EmploymentType {
  fullTime('FullTime', 'Full-time'),
  partTime('PartTime', 'Part-time');

  const EmploymentType(this.api, this.label);
  final String api;
  final String label;

  static EmploymentType parse(String value) => values.firstWhere((t) => t.api == value);
}

enum Unit {
  piece('Piece', 'adet'),
  pack('Pack', 'paket'),
  box('Case', 'koli'),
  kilogram('Kilogram', 'kg'),
  gram('Gram', 'g'),
  liter('Liter', 'L'),
  milliliter('Milliliter', 'ml');

  const Unit(this.api, this.label);
  final String api;
  final String label;

  static Unit parse(String value) => values.firstWhere((u) => u.api == value);
}

enum SupplierType {
  external('External', 'Dış tedarikçi'),
  hq('HQ', 'Merkez');

  const SupplierType(this.api, this.label);
  final String api;
  final String label;

  static SupplierType parse(String value) => values.firstWhere((t) => t.api == value);
}

class Membership {
  Membership.fromJson(Map<String, dynamic> json)
    : branchId = json['branchId'] as String,
      organizationName = json['organizationName'] as String,
      branchName = json['branchName'] as String,
      role = Role.parse(json['role'] as String),
      isActive = json['status'] == 'Active';

  final String branchId;
  final String organizationName;
  final String branchName;
  final Role role;

  /// False while waiting for approval.
  final bool isActive;
}

class StaffMember {
  StaffMember.fromJson(Map<String, dynamic> json)
    : id = json['membershipId'] as String,
      fullName = json['fullName'] as String,
      email = json['email'] as String,
      employmentType = EmploymentType.parse(json['employmentType'] as String),
      role = Role.parse(json['role'] as String),
      isActive = json['status'] == 'Active';

  final String id;
  final String fullName;
  final String email;
  final EmploymentType employmentType;
  final Role role;
  final bool isActive;
}

class Product {
  Product.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      category = json['category'] as String,
      unit = Unit.parse(json['unit'] as String),
      supplierId = json['defaultSupplierId'] as String?,
      isActive = json['isActive'] as bool;

  final String id;
  final String name;
  final String category;
  final Unit unit;
  final String? supplierId;
  final bool isActive;
}

class Supplier {
  Supplier.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      type = SupplierType.parse(json['type'] as String),
      phone = json['whatsAppPhone'] as String?;

  final String id;
  final String name;
  final SupplierType type;
  final String? phone;
}

List<T> parseList<T>(dynamic json, T Function(Map<String, dynamic>) parse) =>
    (json as List).cast<Map<String, dynamic>>().map(parse).toList();
