import 'dart:convert';

import 'package:tmjapp/api/base_api.dart';

/// Persiste a avaliação do passageiro para uma corrida concluída.
///
/// O backend é responsável por associar a corrida ao motorista e recalcular a
/// média pública do perfil dele de forma atômica.
class RideRatingRemoteDataSource {
  RideRatingRemoteDataSource({BaseApi? baseApi})
      : _baseApi = baseApi ?? BaseApi();

  final BaseApi _baseApi;

  Future<void> submitDriverRating({
    required String rideId,
    required int rating,
    String? comment,
  }) async {
    if (rideId.trim().isEmpty) {
      throw Exception('Não foi possível identificar a corrida avaliada.');
    }
    if (rating < 1 || rating > 5) {
      throw Exception('Selecione uma avaliação entre 1 e 5 estrelas.');
    }

    final text = comment?.trim() ?? '';
    final response = await _baseApi.post(
      Uri.parse('v2/passenger/rides/$rideId/rating'),
      body: {'rating': rating, if (text.isNotEmpty) 'comment': text},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (text.isEmpty) return;
      try {
        final payload = jsonDecode(response.body);
        if (payload is Map && payload['commentSaved'] == true) return;
      } catch (_) {}
      throw Exception(
          'O comentário não foi confirmado. Tente novamente ou envie só as estrelas.');
    }

    throw Exception(_errorMessage(response.body));
  }

  String _errorMessage(String body) {
    try {
      final payload = jsonDecode(body);
      if (payload is Map) {
        final message = payload['message'] ?? payload['error'];
        if (message != null && message.toString().trim().isNotEmpty) {
          return message.toString().trim();
        }
      }
    } catch (_) {
      // Mantém uma mensagem segura caso a API não retorne JSON.
    }
    return 'Não foi possível enviar sua avaliação. Tente novamente.';
  }
}
