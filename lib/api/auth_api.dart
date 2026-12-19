import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/data_model/api_response.dart';
import 'package:tmjapp/data_model/response_login.dart';

class Authapi {
  Authapi({BaseApi? baseApi}) : baseApi = baseApi ?? BaseApi();

  final BaseApi baseApi;

  Map<String, dynamic>? _parseJsonObject(Response response) {
    if (response.body.trim().isEmpty) return null;

    final decodedBody = jsonDecode(response.body);
    return decodedBody is Map<String, dynamic> ? decodedBody : null;
  }

  String? _parseMessage(Response response) {
    try {
      final decodedBody = jsonDecode(response.body);
      if (decodedBody is Map<String, dynamic>) {
        final message = decodedBody["message"];
        if (message is String && message.isNotEmpty) {
          return message;
        }
      }
    } catch (_) {}

    return response.reasonPhrase;
  }

  Future<String?> registrationMode() async {
    try {
      final response = await baseApi
          .get(Uri.parse('v2/auth/registration/passenger'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      final mode = body['data']['mode'];
      return mode == 'open' || mode == 'invite_only' || mode == 'paused'
          ? mode as String
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<ApiResponseModel<ResponseLogin?>> login(
      String password, String identifier) async {
    try {
      final cleanedPhone = identifier.contains('@')
          ? null
          : identifier.replaceAll(RegExp(r'[^0-9]'), '');

      final body = {
        // Alguns backends aceitam "identifier" (email ou telefone). Para
        // compatibilidade, enviamos também "email" quando for um e-mail.
        "identifier": identifier,
        "email": identifier.contains('@') ? identifier : null,
        "phone": cleanedPhone != null && cleanedPhone.length >= 10
            ? cleanedPhone
            : null,
        "password": password,
      }..removeWhere((key, value) => value == null);

      Response response =
          await baseApi.post(Uri.parse("v2/auth/login"), body: body);

      if (response.statusCode == 429) {
        final seconds = int.tryParse(response.headers['retry-after'] ?? '');
        throw Exception(seconds != null && seconds > 0 && seconds <= 3600
            ? 'Muitas tentativas. Aguarde ${seconds}s antes de tentar novamente.'
            : 'Muitas tentativas. Aguarde antes de tentar novamente.');
      }

      if (response.statusCode == 200) {
        final decodedBody = jsonDecode(response.body);
        final loginPayload = decodedBody is Map<String, dynamic>
            ? (decodedBody["data"] is Map<String, dynamic>
                ? decodedBody["data"]
                : decodedBody)
            : null;
        if (loginPayload == null || !loginPayload.containsKey("token")) {
          return ApiResponseModel(response, null);
        }
        ResponseLogin responseLogin = ResponseLogin.fromJson(loginPayload);
        return ApiResponseModel(response, responseLogin);
      } else {
        final message =
            _parseMessage(response) ?? "Não foi possível autenticar.";
        throw Exception(message);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<Map<String, dynamic>?>> forgotPassword(
      String email) async {
    try {
      final response = await baseApi.post(
        Uri.parse("v2/auth/forgot-password"),
        body: {"email": email},
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final responseBody = _parseJsonObject(response);
        final nestedData = responseBody?["data"];
        final data = nestedData is Map<String, dynamic> ? nestedData : null;
        final success = responseBody?["success"] ?? data?["success"];
        final emailSent = responseBody?["emailSent"] ??
            responseBody?["email_sent"] ??
            responseBody?["sent"] ??
            data?["emailSent"] ??
            data?["email_sent"] ??
            data?["sent"];

        if (success == false || emailSent == false) {
          throw Exception(
            _parseMessage(response) ??
                (data?["message"]?.toString().trim().isNotEmpty == true
                    ? data!["message"].toString()
                    : null) ??
                'O servidor não confirmou o envio do e-mail.',
          );
        }

        return ApiResponseModel(response, responseBody);
      }

      throw Exception(_parseMessage(response) ?? "Falha ao solicitar reset.");
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<Map<String, dynamic>?>> verifyResetCode(
      String email, String code) async {
    try {
      final response = await baseApi.post(
        Uri.parse("v2/auth/forgot-password/verify"),
        body: {
          "email": email,
          "code": code,
        },
      );

      if (response.statusCode == 200) {
        return ApiResponseModel(response, jsonDecode(response.body));
      }

      throw Exception(_parseMessage(response) ?? "Codigo invalido.");
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<Map<String, dynamic>?>> resetPassword(
      String email, String code, String newPassword) async {
    try {
      final response = await baseApi.post(
        Uri.parse("v2/auth/reset-password"),
        body: {
          "email": email,
          "code": code,
          "newPassword": newPassword,
        },
      );

      if (response.statusCode == 200) {
        return ApiResponseModel(response, jsonDecode(response.body));
      }

      throw Exception(_parseMessage(response) ?? "Falha ao redefinir senha.");
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<ResponseLogin?>> getUser(
      String password, String email) async {
    try {
      Response response = await baseApi.get(
        Uri.parse("users/1"),
      );

      if (response.statusCode == 200) {
        ResponseLogin responseLogin =
            ResponseLogin.fromJson(jsonDecode(response.body));
        return ApiResponseModel(response, responseLogin);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<ResponseLogin?>> loginWithPhone(String phone) async {
    try {
      var body = {"phone": phone};
      Response response =
          await baseApi.post(Uri.parse("users/auth-phone"), body: body);

      if (response.statusCode == 200) {
        ResponseLogin responseLogin =
            ResponseLogin.fromJson(jsonDecode(response.body));
        return ApiResponseModel(response, responseLogin);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<ResponseLogin?>> signUp(String phone, String name,
      String lastName, String gender, String email, String password) async {
    try {
      var body = {
        "name": "$name $lastName",
        "email": email,
        "password": password,
        "password_confirmation": password,
        "phone": phone,
        "role": "passenger"
      };

      Response response =
          await baseApi.post(Uri.parse("v2/auth/register"), body: body);

      if (response.statusCode == 201) {
        final decodedBody = jsonDecode(response.body);
        final signupPayload = decodedBody is Map<String, dynamic>
            ? (decodedBody["data"] is Map<String, dynamic>
                ? decodedBody["data"]
                : decodedBody)
            : null;

        if (signupPayload == null || !signupPayload.containsKey("token")) {
          return ApiResponseModel(response, null);
        }
        ResponseLogin responseSignUp = ResponseLogin.fromJson(signupPayload);
        return ApiResponseModel(response, responseSignUp);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<ResponseLogin?>> registerPassenger({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String confirmPassword,
    String? inviteCode,
  }) async {
    try {
      final normalizedName = name.trim();
      final normalizedEmail = email.trim().toLowerCase();
      final normalizedPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
      if (normalizedName.isEmpty ||
          normalizedEmail.isEmpty ||
          normalizedPhone.isEmpty ||
          password.isEmpty ||
          confirmPassword.isEmpty) {
        throw Exception(
          'Não foi possível cadastrar: um campo obrigatório chegou vazio.',
        );
      }
      if (password != confirmPassword) {
        throw Exception('As senhas não conferem.');
      }
      final body = {
        "name": normalizedName,
        "email": normalizedEmail,
        "password": password,
        "password_confirmation": confirmPassword,
        "phone": normalizedPhone,
        "role": "passenger",
        if (inviteCode?.trim().isNotEmpty == true)
          "inviteCode": inviteCode!.trim(),
      };

      final response =
          await baseApi.post(Uri.parse("v2/auth/register"), body: body);

      if (kDebugMode) {
        debugPrint(
          'REGISTER status=${response.statusCode} '
          'nameLength=${normalizedName.length} '
          'emailLength=${normalizedEmail.length} '
          'phoneLength=${normalizedPhone.length} '
          'passwordLength=${password.length} '
          'confirmationLength=${confirmPassword.length}'
          '${response.statusCode >= 400 ? ' response=${response.body}' : ''}',
        );
      }

      if (response.statusCode == 201) {
        final decodedBody = jsonDecode(response.body);
        final signupPayload = decodedBody is Map<String, dynamic>
            ? (decodedBody["data"] is Map<String, dynamic>
                ? decodedBody["data"]
                : decodedBody)
            : null;

        if (signupPayload == null || !signupPayload.containsKey("token")) {
          return ApiResponseModel(response, null);
        }

        final responseSignUp = ResponseLogin.fromJson(signupPayload);
        return ApiResponseModel(response, responseSignUp);
      }

      throw Exception(_parseMessage(response) ?? "Falha ao cadastrar usuario.");
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<void> sendEmailVerificationCode() async {
    final response = await baseApi.post(
      Uri.parse('v2/auth/email/send-code'),
      body: const <String, dynamic>{},
    );
    _ensureEmailVerificationSuccess(
      response,
      fallbackMessage: 'Não foi possível enviar o código de verificação.',
    );
  }

  Future<void> verifyEmailVerificationCode(String code) async {
    final response = await baseApi.post(
      Uri.parse('v2/auth/email/verify'),
      body: {'code': code.trim()},
    );
    _ensureEmailVerificationSuccess(
      response,
      fallbackMessage: 'Não foi possível confirmar o e-mail.',
    );
  }

  void _ensureEmailVerificationSuccess(
    Response response, {
    required String fallbackMessage,
  }) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_parseMessage(response) ?? fallbackMessage);
    }

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final data = decoded['data'];
        final nested = data is Map<String, dynamic> ? data : null;
        if (decoded['success'] == false || nested?['success'] == false) {
          final message = decoded['message'] ??
              nested?['message'] ??
              decoded['error'] ??
              fallbackMessage;
          throw Exception(message.toString());
        }
      }
    } on FormatException {
      // Algumas respostas de sucesso da API não têm corpo JSON.
    }
  }

  Future<ApiResponseModel<Map<String, String>?>> verifyEmail(
      int id, String email) async {
    try {
      var body = {
        "id": "$id",
        "email": email,
      };

      Response response =
          await baseApi.post(Uri.parse("users/verify-email"), body: body);

      if (response.statusCode == 200) {
        Map<String, String>? responseVerifyEmail = jsonDecode(response.body);
        return ApiResponseModel(response, responseVerifyEmail);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<Map<String, String>?>> updateUsers(String phone,
      String name, String lastName, String email, String password) async {
    try {
      var body = {
        "name": "$name $lastName",
        "email": email,
        "password": password,
        "phone": phone,
        "role": "passenger"
      };

      Response response = await baseApi.patch(Uri.parse("users/1"), body: body);

      if (response.statusCode == 200) {
        Map<String, String>? responseUpdate = jsonDecode(response.body);
        return ApiResponseModel(response, responseUpdate);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<void>> updateProfilePhoto(
      String base64Image, String token, String userId) async {
    try {
      var body = {
        "profilePhoto": base64Image,
      };

      Response response = await baseApi.post(
        Uri.parse("users/$userId/update-profile"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
        body: body,
      );

      if (response.statusCode == 200) {
        return ApiResponseModel(response, null);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<void>> sendNewCode(
      String token, String userId) async {
    try {
      Response response = await baseApi.post(
        Uri.parse("users/newcode-phone"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
        body: {"userId": userId},
      );

      if (response.statusCode == 200) {
        return ApiResponseModel(response, null);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<void>> verifyPhone(
      String token, String userId, String code) async {
    try {
      Response response = await baseApi.post(
        Uri.parse("users/verify-phone"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
        body: {"userId": userId, "code": code},
      );

      if (response.statusCode == 200) {
        return ApiResponseModel(response, null);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<void>> changePhone(
      String token, String userId, String newPhone) async {
    try {
      var body = {
        "userId": userId,
        "newPhone": newPhone,
      };

      Response response = await baseApi.post(
        Uri.parse("users/change-phone"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        return ApiResponseModel(response, null);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }

  Future<ApiResponseModel<Map<String, dynamic>?>> createRide(
      String userId,
      Map<String, dynamic> pickupLocation,
      Map<String, dynamic> destinationLocation) async {
    try {
      var body = {
        "userId": userId,
        "pickup_location": pickupLocation,
        "destination_location": destinationLocation,
      };

      Response response = await baseApi.post(
        Uri.parse("rides/create"),
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        Map<String, dynamic>? responseData = jsonDecode(response.body);
        return ApiResponseModel(response, responseData);
      } else {
        return ApiResponseModel(response, null);
      }
    } catch (error, stackTrace) {
      return ApiResponseModel.fromException(error, stackTrace, null);
    }
  }
}
