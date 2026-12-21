# 🔥 Queimai

**Abriu, conectou, pedalou. E queimou um Big Mac.**

## Domingo tranquilo, resolvi reinventar a roda

Era um domingo tranquilo. Eu podia ter descansado, assistido um filme,
feito qualquer coisa de gente normal. Mas não: resolvi reinventar a roda
e fazer meu próprio aplicativo de pedal indoor. 😅

Eu gosto demais do Zwift, de verdade. Só que eu queria uma aplicação
minha, sem pagar nada, pra usar **100% da potência do meu rolo** aqui
dentro de casa: elevação/inclinação simulada, zona de potência, zona
cardíaca, extrair o máximo do bichinho. Meu rolo é um ThinkRider XX Pro,
mas o app fala os protocolos padrão (**Bluetooth FTMS** e **ANT+ FE-C**),
então funciona com qualquer rolo inteligente moderno.

E tem outra coisa: abrir o Zwift, esperar carregar o mundo virtual,
conectar tudo e começar a pedalar demora. Muita gente (eu incluso) só
quer girar a perna 30 minutos, ver os números e saber quanto queimou.
O Queimai é o **anti-Zwift**: um ciclocomputador simples, rápido e com
uma pegada meio maluca.

## O que já está funcionando

- ⚡ **Rápido e 100% offline**: abre em segundos, reconecta sozinho no
  último rolo/cinta/dongle usado e já sai pedalando. Sem conta, sem
  cadastro e sem servidor — tudo salvo localmente no aparelho.
- 📡 **Bluetooth FTMS + ANT+ USB (Desktop)**:
  - **BLE padrão**: rolos inteligentes (`0x1826 / 0x2AD2 / 0x2AD9`) e
    cintas cardíacas (`0x180D / 0x2A37`), com reconexão automática.
  - **ANT+ USB nativo no computador** (macOS via IOKit nativo sem
    dependências, Linux/Windows via `libusb`): lê rolos **FE-C**,
    medidores de potência e cintas cardíacas simultaneamente.
  - **Modo Simulador embutido** para testar qualquer tela mesmo longe do
    rolo.
- 📊 **Ciclocomputador completo**: potência com zonas de FTP (Z1–Z6),
  cadência atual e média, batimento e zonas cardíacas (Z1–Z5),
  velocidade, distância, tempo ativo (auto-pausa em `0 W`), calorias
  reais (`kJ ≈ kcal`), tela travada durante o treino e botão de
  **segurar 2s para finalizar**.
- 🎛️ **Modo ERG opcional**: trava a potência alvo no rolo (BLE FTMS
  `0x2AD9` e ANT+ FE-C `Page 0x31`) com botões grandes de **clicar e
  segurar** (`±10 W`).
- 🗺️ **Simulação de Rotas com Mapa Virtual (`.GPX` e `.FIT`)**:
  - Importa qualquer rota `.GPX` ou `.FIT` ou usa circuitos prontos
    (*Pista Oval Speed 2 km*, *Circuito Serra 6 km* e *Grande Volta da
    Serra 25 km*).
  - **Mapa 2D virtual** que começa cinza e vai ganhando cor conforme
    você pedala, com bolinha direcional ao vivo, perfil de altimetria,
    **modo circuito em loop** (*Volta 1, Volta 2...*), controle de
    realismo (`50% / 75% / 100%`) e envio real da inclinação (%) para o
    rolo (BLE `0x11` e ANT+ FE-C `Page 0x33`).
  - Navegação lateral com **`PageView`** para alternar entre o mapa e os
    dados completos sem sair do treino.
- 🏋️ **Treinos Estruturados por Zonas (ERG automático)**:
  - Importa arquivos **`.ZWO`** (Zwift / Intervals.icu / TrainingPeaks),
    **`.MRC` / `.ERG`** e **`.FIT` Workout**, além de presets prontos
    (como *Tiros Z4 8× 30s / 1m30s*, *Sweet Spot 2×10* e *Giro Rápido*).
  - Gráfico colorido por zona de FTP, contagem regressiva do bloco,
    prévia do próximo intervalo, ajuste rápido de intensidade (`±5%`) e
    pular bloco.
- 💾 **Gravação automática em `.FIT` + Card compartilhável**:
  - Ao finalizar, grava um arquivo **`.FIT` padrão** (com CRC-16,
    potência, cadência, FC, calorias e GPS/altimetria da rota) salvo
    localmente — com botão para salvar direto em **Downloads** no
    computador ou escolher a pasta no **Android / iOS**.
  - Gera card visual PNG para postar + histórico local completo no
    aparelho.
- 👤 **Perfil e Zonas local**: configuração de FTP, peso, idade, FC
  máxima e eficiência metabólica.
- 🔓 **Código aberto (MIT)**: livre pra baixar, usar e melhorar. Também
  é parte do meu portfólio — se você chegou aqui pelo meu currículo,
  seja bem-vindo. 👋

## Próximos passos / Intenções futuras

- 🍔 **Alimentos enchendo de cor + celebração**: escolher o lanche-alvo
  (cookie, pizza, Big Mac, pizza inteira da semana) e ver a ilustração
  enchendo de cor conforme as calorias sobem, com celebração ao
  completar.
- 🧡 **Integração direta com o Strava**: autenticar e subir o `.FIT`
  direto pra lá (hoje já dá pra salvar o `.FIT` em 1 clique e enviar).

## Plataformas

Roda em **macOS, Windows, Linux, Android e iOS** (Flutter).

Web não roda. E nem faz sentido rodar: pra que pedalar no navegador?
Vai conectar o rolo na aba do Chrome? 😂

## Screenshots

<!-- TODO (Luiz): soltar os prints em assets/ e descomentar a tabela abaixo.
| Início | Pedalando | Mapa da Rota | Resumo |
|---|---|---|---|
| ![Início](assets/screenshot-inicio.png) | ![Pedalando](assets/screenshot-pedalando.png) | ![Mapa](assets/screenshot-mapa.png) | ![Resumo](assets/screenshot-resumo.png) |
-->

*Prints chegando em breve!*

## Como funciona

1. Abra o app — ele reconecta automaticamente no último rolo/cinta/ANT+
   (ou toque em **Conectar sensores** / **Modo simulador**).
2. Escolha entre **Pedalar agora** (livre ou ERG), **Rotas (Mapa)** com
   `.GPX`/`.FIT` ou circuitos prontos, ou **Treinos (ERG)** com blocos
   por zona de FTP.
3. Pedale acompanhando os números, o mapa ganhando cor ou os blocos de
   intervalo — deslizando pro lado para alternar as telas.
4. Segure **Finalizar** por 2 segundos para salvar o histórico, baixar o
   arquivo **`.FIT`** e compartilhar o card do resultado.

## Status

🚀 **Funcional e em evolução ativa.** Nasceu num domingo de dezembro de
2026 e já roda de verdade no rolo (BLE FTMS + ANT+ USB), com simulação
de subidas em rotas reais, treinos estruturados em ERG e gravação em
`.FIT`. O plano completo está em [`docs/PLANO.md`](docs/PLANO.md).

## Compatibilidade

- **Bluetooth LE**: qualquer rolo com **FTMS** (*Fitness Machine
  Service* — ThinkRider XX Pro, Wahoo KICKR, Tacx Neo, Elite Direto e
  similares) e cintas cardíacas **HRS**.
- **ANT+ USB (Desktop)**: dongles Dynastream/Garmin (`0x0FCF:0x1008` /
  `0x1009`) com rolos **FE-C**, medidores de potência e cintas **HRM**.

## Licença

[MIT](LICENSE) — usar, copiar e modificar livremente, mantendo o aviso
de copyright.

---

*Feito por um humano, num domingo, reinventando a roda — literalmente,
a roda da bike.* 🚴
