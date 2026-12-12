import 'dart:convert';

import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/friend_ride/domain/entities/friend_driver.dart';
import 'package:tmjapp/features/friend_ride/domain/services/friend_phone.dart';

class FriendDriverRemoteDataSource {
  FriendDriverRemoteDataSource({BaseApi? baseApi})
      : _baseApi = baseApi ?? BaseApi();

  final BaseApi _baseApi;

  Future<FriendDriver?> findActiveDriverByPhone(String phone) async {
    final local = brazilianFriendPhone(phone);
    if (local == null) return null;
    final res = await _baseApi.post(
        Uri.parse('v2/passenger/friend-ride/lookup'),
        body: {'phone': local});
    if (res.statusCode == 404) return null;
    if (res.statusCode == 429) {
      throw Exception('Aguarde um minuto antes de buscar novamente.');
    }
    if (res.statusCode != 200)
      throw Exception('Não foi possível buscar o motorista.');
    final data = (jsonDecode(res.body) as Map<String, dynamic>)['driver'];
    if (data is! Map || data['selection'] is! String || data['name'] is! String)
      return null;
    return FriendDriver(
        selection: data['selection'] as String, name: data['name'] as String);
  }
}
