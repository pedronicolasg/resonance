# Contribuindo

Obrigado pelo interesse! Este é um projeto pessoal aberto ao público; issues e pull requests são bem-vindos.

## Ambiente

Requisitos e comandos de execução estão no [README](README.md#como-rodar). Visão geral do código em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

```bash
flutter pub get
```

## Antes de abrir um pull request

Rode o mesmo que o CI roda:

```bash
dart format --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
```

- Mantenha a mudança pequena e focada em um assunto.
- Adicione ou atualize testes quando mexer em lógica (fila, biblioteca, playlists, downloads).
- Se alterar a versão, mantenha `pubspec.yaml` e `appVersion` em `lib/ui/screens/settings_screen.dart` iguais (há um teste que confere) e registre no [CHANGELOG](CHANGELOG.md).
- Respeite as regras do projeto: ler só a pasta `Music`, sem `MANAGE_EXTERNAL_STORAGE`, sem telemetria, arquivos de áudio nunca alterados.

## Commits

Mensagens curtas, no imperativo e em português, por exemplo: `Corrige fila ao remover a faixa atual`.

## Segurança

Não abra issue pública para vulnerabilidades. Veja [SECURITY.md](SECURITY.md).
