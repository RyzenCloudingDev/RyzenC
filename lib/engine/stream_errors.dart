/// Erros do início da sessão de streaming: texto amigável e quais valem uma nova tentativa automática.

/// Falhas que costumam ser passageiras (o servidor da Microsoft não respondeu a tempo).
bool isTransientStreamError(String raw) {
  final s = raw.toLowerCase();
  return s.contains('-2117991997') ||
      s.contains('policyenforcement') ||
      s.contains('family safety') ||
      s.contains('timeout waiting for');
}

/// Troca a mensagem técnica por uma explicação em português. Mensagens desconhecidas passam sem mudança.
String friendlyStreamError(String raw) {
  final s = raw.toLowerCase();
  if (s.contains('-2117991997') || s.contains('policyenforcement') || s.contains('family safety')) {
    return 'A Microsoft não respondeu a tempo ao checar as configurações de Family Safety da sua conta.\n'
        'Costuma ser instabilidade do servidor: tente de novo em alguns instantes.\n'
        'Se repetir sempre, entre em account.microsoft.com/family e confira se a conta não está '
        'num grupo familiar com restrições e se a data de nascimento está correta.\n'
        '(código -2117991997)';
  }
  return raw;
}
