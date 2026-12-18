# Vigia — iPhone 8 como câmera de estoque com IA e alerta por ligação

## O que o app faz

1. Usa a câmera traseira e roda o **detector de pessoas do próprio iOS** (rede neural da Apple, no aparelho, sem internet) duas vezes por segundo.
2. Quando vê uma pessoa em leituras seguidas, manda a foto para o **Claude** (IA de visão) confirmar que é uma pessoa de verdade e descrever a cena. Isso derruba alarmes falsos de sombra, reflexo e caixas.
3. Se confirmado, **liga para o seu celular pelo Twilio** e fala em português: “Alerta! Alguém entrou no estoque. *(descrição da IA)*”. Se você não atender, tenta de novo.
4. Ao mesmo tempo manda **fotos pelo Telegram** (a do alerta e mais 3, a cada 5 s).
5. **Energia:** se o carregador ficar desconectado por 60 s, ele **liga para você**. Liga de novo se a bateria chegar a 30% sem carregar. Avisa no Telegram quando voltar a carregar.
6. **Heartbeat:** a cada 2 min avisa o healthchecks.io que está vivo. Se o app fechar, o iPhone desligar, travar ou a internet cair, os avisos param e o **healthchecks.io avisa você**, inclusive por ligação.
7. Também avisa se a câmera travar, se a imagem ficar escura demais (luz apagada ou câmera coberta) e se o iPhone esquentar.
8. Pelo Telegram você controla de longe: `/status`, `/foto`, `/armar`, `/desarmar`, `/auto`, `/testeligacao`.

Modo **Horário** (padrão): arma às 19h e desarma às 7h. Dá para mudar na configuração ou forçar Armado/Desarmado.

---

## 1. Como instalar: depende da versão do iOS

Veja em **Ajustes › Geral › Sobre › Versão do iOS** no iPhone 8.

| Versão do iOS | Melhor caminho | Observação |
|---|---|---|
| 14.0 até 16.6.1, ou 16.7 RC | **TrollStore** | Instalação permanente e grátis. **Não atualize o iOS.** |
| 16.7, 16.7.1 ou mais nova | **Conta Apple Developer paga** (US$ 99/ano) + Xcode ou Sideloadly | A assinatura dura 1 ano. |
| Qualquer uma | Apple ID grátis + Sideloadly/AltStore | **Não recomendado:** a assinatura vence em 7 dias, o app para de abrir e reinstalar fecha o app. Se usar mesmo assim, o heartbeat avisa quando ele cair. |

## 2. Gerar o arquivo .ipa

**Opção A — sem Mac (GitHub Actions)**
1. Crie um repositório **privado** no GitHub e suba esta pasta inteira, incluindo `.github/`.
2. Abra a aba **Actions › Gerar IPA › Run workflow**.
3. Quando terminar, baixe o artefato **Vigia-ipa** (vem num .zip com o `Vigia.ipa` dentro).
4. Instale com o TrollStore (abra o .ipa nele) ou com o Sideloadly, que assina com o seu Apple ID.

**Opção B — com Mac**
```bash
brew install xcodegen
xcodegen generate
open Vigia.xcodeproj
```
No Xcode, selecione seu time em *Signing & Capabilities*, conecte o iPhone 8 e clique em Run.

> O código não foi compilado antes da entrega. Se a primeira compilação der erro, copie o log do erro e me mande que eu corrijo.

## 3. Contas e chaves

**Twilio (a ligação)**
1. Crie a conta em twilio.com e compre um número com voz. Um número dos EUA é o mais fácil de obter; os números brasileiros exigem documentação.
2. Em **Voice › Settings › Geo Permissions**, habilite **Brazil**.
3. Crie uma **API Key** (Account › API keys). Anote o *SID* (SK…) e o *Secret*.
4. Na conta de teste (trial) só dá para ligar para números verificados, e a ligação toca um aviso antes da mensagem. Verifique seu celular ou adicione crédito.

**Anthropic (a IA)**
Gere uma chave em console.anthropic.com e adicione créditos. O modelo padrão é o `claude-haiku-5-5` (rápido e barato). Dá para trocar por `claude-sonnet-5-5`.

**Telegram (fotos e comandos)**
1. No Telegram, fale com o **@BotFather** › `/newbot` e copie o token.
2. Coloque só o token no app, salve e mande qualquer mensagem ao seu bot. Ele responde com o **ID do seu chat**. Coloque esse número em `telegramChatId` e salve de novo.
   Só esse chat consegue dar comandos.

**healthchecks.io (avisa se o iPhone morrer)**
1. Crie um check com **Period = 5 min** e **Grace = 5 min**.
2. Em *Integrations*, adicione **Phone Call** (as ligações têm cota mensal conforme o plano) e/ou Telegram.
3. Copie a URL de ping (`https://hc-ping.com/...`) para `healthcheckURL`.

## 4. Configurar o app

1. Preencha o `config-exemplo.json` no computador com as suas chaves.
2. Mande para o iPhone pelas Notas, por AirDrop ou por e-mail, e copie o texto.
3. No app: ⚙️ › **Colar configuração (JSON)** › **Salvar**.

As chaves ficam salvas só no iPhone.

## 5. Montagem no estoque

- **Luz:** a câmera do iPhone não enxerga no escuro (não tem infravermelho). Deixe uma lâmpada LED pequena acesa à noite. Se a imagem ficar escura, o app avisa no Telegram.
- **Posição:** no alto, de frente para a porta, sem contraluz.
- **Energia:** use um carregador e um cabo de boa qualidade, tire a capinha e deixe o aparelho em local ventilado. Ative **Ajustes › Bateria › Saúde da Bateria › Carregamento Otimizado**. Olhe de vez em quando se a bateria está estufando.
- **Internet:** além do Wi-Fi, coloque um **chip pré-pago com dados**. Se faltar luz, o roteador cai, mas o iPhone continua na bateria e alerta pelo 4G.
- **Manter o app aberto:** ative **Ajustes › Acessibilidade › Acesso Guiado** com uma senha. Abra o Vigia, aperte o botão Home 3 vezes e toque em **Iniciar**. Assim ninguém fecha o app.
- Desative as **atualizações automáticas do iOS**. Com TrollStore isso é essencial.
- Use o botão **Escurecer** para baixar o brilho e reduzir o calor.

## 6. Testes antes de confiar

- [ ] Ligação de teste (botão no app ou `/testeligacao`)
- [ ] Testar a IA com a imagem atual
- [ ] Foto de teste no Telegram
- [ ] Mude para **Armado** e passe na frente da câmera: deve chegar a ligação e as fotos
- [ ] Tire o carregador e espere 60 s: deve chegar a ligação
- [ ] Feche o app: em cerca de 10 minutos, o healthchecks.io deve avisar
- [ ] `/status` no Telegram

## Limitações

- O app precisa ficar **aberto na tela**, porque o iOS não deixa usar a câmera em segundo plano. Por isso o Acesso Guiado.
- Se a ligação cair na caixa postal, o Twilio conta como atendida e não tenta de novo. As fotos no Telegram continuam chegando.
- Se a IA estiver fora do ar, o app **liga mesmo assim** (prefere alarme falso a ficar quieto).
