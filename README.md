# Transcritor

App para revisar transcrições do Whisper com o áudio ou o vídeo sincronizado. Funciona inteiro pelo teclado.

- **iPad e Mac:** SwiftUI (iPadOS/macOS 26), Mac pelo Mac Catalyst.
- **Android e Windows:** Flutter, na pasta `multiplataforma`.

O código antigo do app Vigia está na branch `vigia`.

## Gerar

Cada push na `main` gera os apps no GitHub Actions:

- **Gerar IPA** › artefato `Transcritor-ipa` (sem assinatura, para sideload).
- **Gerar Mac** › artefato `Transcritor-Mac`.
- **Android e Windows** › artefatos `Transcritor-Android` e `Transcritor-Windows`.

## Formatos

- Transcrição: JSON do Whisper (openai-whisper, mlx-whisper, faster-whisper, WhisperX, whisper.cpp, insanely-fast-whisper), ElevenLabs, AssemblyAI, Deepgram, SRT, VTT, TSV, LRC e TXT.
- Exportação: Word (.docx), TXT, SRT, VTT e JSON.

Os atalhos de teclado estão em **Ajustes › Atalhos de teclado** (⌘/).
