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
mas o app fala o protocolo padrão (Bluetooth FTMS), então funciona com
qualquer rolo inteligente moderno.

E tem outra coisa: abrir o Zwift, esperar carregar o mundo virtual,
conectar tudo e começar a pedalar demora. Muita gente (eu incluso) só
quer girar a perna 30 minutos, ver os números e saber quanto queimou.
O Queimai é o **anti-Zwift**: um ciclocomputador simples, rápido e com
uma pegada meio maluca.

## A ideia maluca

Você escolhe o alimento que quer queimar hoje — um cookie, um pedaço de
pizza, um Big Mac — e ele aparece grande na tela, cinza, **enchendo de
cor conforme você pedala**. Completou? Celebração na tela:

> *"Você queimou as calorias de um Big Mac!"*

No fim do pedal dá pra compartilhar o card: *"Hoje eu queimei um Big Mac
e meio."* É bobo? É. Funciona pra motivar? Funciona demais.

## O que já tem / está entrando

- ⚡ **Rápido**: abre em segundos, conecta no rolo e já pedala. Sem conta,
  sem cadastro, sem servidor. Tudo fica salvo localmente no aparelho.
- 🍔 **Cardápio de metas**: de ~120 kcal (cookie) até ~2.500 kcal
  (pizza inteira, o chefão da semana).
- 📊 **Números que importam**: potência, zona de potência (FTP),
  cadência, velocidade, batimento e zona cardíaca, calorias em destaque.
- 🎛️ **Controla o rolo**: modo ERG (potência alvo), resistência e
  simulação de inclinação via FTMS.
- 🗺️ **Simulação inteligente de percurso**: importa uma atividade
  `.FIT` ou `.GPX` e o app simula o trajeto no rolo, com a elevação
  mexendo na resistência — pedalar a rota de verdade sem sair de casa.
- 🏋️ **Treino estruturado por zonas**: estilo workout, com blocos de
  zona 1, 2, 3, tiros na zona 4 e descanso, o rolo obedecendo a
  potência de cada bloco.
- 🔓 **Aberto**: código livre pra qualquer pessoa baixar, usar e
  melhorar. Também é parte do meu portfólio — se você chegou aqui pelo
  meu currículo, seja bem-vindo. 👋

## Intenções futuras

- 🧡 **Integração com o Strava**: autenticar com a conta da pessoa e
  subir a atividade direto pra lá. É plano, sem data prometida — mas a
  intenção está registrada aqui pra quem for ver o projeto saber que o
  negócio tem procedimento.

## Plataformas

Roda em **Windows, Mac, Linux, Android e iOS** (Flutter). Isso já cobre
mais de 90% da usabilidade.

Web não roda. E nem faz sentido rodar: pra que pedalar no navegador?
Vai conectar o rolo na aba do Chrome? 😂

## Screenshots

<!-- TODO (Luiz): soltar os prints em assets/ e descomentar a tabela abaixo.
| Início | Pedalando | Resumo |
|---|---|---|
| ![Início](assets/screenshot-inicio.png) | ![Pedalando](assets/screenshot-pedalando.png) | ![Resumo](assets/screenshot-resumo.png) |
-->

*Prints chegando em breve — por enquanto, imagina um Big Mac enchendo de
cor. É basicamente isso, só que mais bonito.*

## Como funciona

1. Abra o app e toque em conectar — ele procura rolos FTMS e cintas
   cardíacas por Bluetooth.
2. Escolha o alimento que quer queimar hoje (ou importe um FIT/GPX, ou
   monte o treino por zonas).
3. Pedale. O alimento enche de cor, os números andam, as zonas mudam.
4. Termine e compartilhe o card do que você queimou.

## Status

🚧 **Em desenvolvimento ativo.** Nasceu num domingo de dezembro de 2026 e
já está ficando completinho: não tem pedal virtual, mas simula boa parte
do que muito aplicativo pago proporciona. O plano completo —
telas, protocolo FTMS, cálculo de calorias, arquitetura e roadmap em
fases com checklist — está em [`docs/PLANO.md`](docs/PLANO.md).

## Compatibilidade

Qualquer rolo inteligente com **Bluetooth FTMS** (Fitness Machine
Service): ThinkRider XX Pro, Wahoo KICKR, Tacx Neo, Elite Direto e
similares. Cinta cardíaca Bluetooth (Heart Rate Service) opcional.

## Licença

Proposta: [MIT](https://choosealicense.com/licenses/mit/) — usar, copiar
e modificar livremente, mantendo o aviso de copyright. (Arquivo `LICENSE`
a adicionar.)

---

*Feito por um humano, num domingo, reinventando a roda — literalmente,
a roda da bike.* 🚴
