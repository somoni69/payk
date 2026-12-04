class ApiException implements Exception {
  ApiException(this.status, this.message, {this.code});

  final int status;
  final String message;

  /// Код ошибки (например, раздел «Вакансии»: `age`, `birth_date`, `duplicate`, `blocked`, `no_phone`).
  final String? code;

  @override
  String toString() => message;
}

String errorText(Object error) {
  if (error is ApiException && error.message.trim().isNotEmpty) return error.message;
  return 'Не удалось загрузить данные';
}
