import 'package:equatable/equatable.dart';

class User extends Equatable {
  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.gold,
    required this.vipLevel,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        gold: (json['gold'] as num?)?.toInt() ?? 0,
        vipLevel: (json['vip_level'] as num?)?.toInt() ?? 0,
      );

  final int id;
  final String name;
  final String email;
  final int gold;
  final int vipLevel;

  @override
  List<Object?> get props => [id, name, email, gold, vipLevel];
}
