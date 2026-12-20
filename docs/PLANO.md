# Queimai — Plano de desenvolvimento

> Documento vivo. Ideia nascida em 20/12/2026. Objetivo: um app de
> ciclismo indoor simples, rápido e divertido, aberto no GitHub para
> qualquer pessoa baixar e pedalar.

## 1. Visão

**Abriu, conectou, pedalou.**

O Queimai é um ciclocomputador indoor com uma pegada maluca: em vez de um
mundo virtual, a tela principal é um **alimento que você escolheu queimar**
— um cookie, um pedaço de pizza, um Big Mac. Ele começa cinza e vai
**enchendo de cor conforme as calorias queimadas sobem**. Ao completar:
celebração na tela, *"Você queimou as calorias de um Big Mac!"*

### Público

- Quem tem rolo inteligente e quer treinar sem assinatura e sem esperar
  o Zwift/MyWhoosh carregar.
- Quem pedala para emagrecer/se manter e se motiva com meta visual e
  concreta ("queimar o lanche de ontem") mais do que com avatar virtual.
- Curiosos e devs: código aberto, protocolo FTMS documentado, fácil de
  contribuir.

### Diferenciais vs Zwift / MyWhoosh

| | Zwift / MyWhoosh | Queimai |
|---|---|---|
| Tempo até pedalar | minutos (login, loading, mundo 3D) | segundos |
| Conta/assinatura | obrigatória / paga | nenhuma |
| Foco | mundo virtual, corrida, social | números + meta de calorias |
| Internet | necessária | não precisa |
| Código | fechado | aberto (MIT proposta) |
| Peso do app | GBs | leve |

O Queimai **não** tenta substituir corrida virtual nem treino estruturado
profissional. Ele substitui o "só quero girar 30 min e ver quanto
queimei".

### Princípios

1. **Velocidade acima de tudo**: do toque no ícone ao primeiro watt em
   menos de 10 segundos (rolo já pareado).
2. **Zero fricção**: sem conta, sem servidor, sem cadastro. Tudo local.
3. **Um número manda**: calorias queimadas / progresso do alimento. O
   resto é apoio.
4. **Qualquer rolo FTMS**: nada de código específico de marca. O
   ThinkRider XX Pro do autor é o rolo de referência dos testes.
5. **Divertido sem ser infantil**: visual limpo, celebração na medida.

## 2. Funcionalidades

### MVP (v0.1)

- [ ] Conectar em rolo FTMS por Bluetooth (scan, parear, lembrar o último)
- [ ] Ler em tempo real: potência (W), cadência (rpm), velocidade (km/h),
      distância
- [ ] Conectar cinta cardíaca BLE (batimento bpm) — opcional
- [ ] Perfil local: peso, idade, FTP, FC máxima (com estimativa 220−idade)
- [ ] Escolher alimento-alvo no cardápio antes de pedalar
- [ ] Tela de pedal: alimento enchendo de cor + calorias + potência +
      zona de potência + cadência + FC + zona cardíaca + tempo
- [ ] Pausar/retomar/finalizar treino
- [ ] Celebração ao completar o alimento (confete + som opcional) e
      próximo alimento da fila
- [ ] Resumo do treino ao final (tempo, distância, potência média/máx,
      FC média/máx, kcal, alimentos queimados)
- [ ] Histórico local de treinos
- [ ] Card compartilhável do resultado (imagem gerada no aparelho)

### Pós-MVP (v0.2+)

- [ ] Controle do rolo: modo ERG (potência alvo com botões +/−),
      resistência manual, simulação de inclinação (%)
- [ ] Treinos intervalados simples (blocos de potência/tempo, ex.:
      5× 3 min forte / 2 min leve) com ERG automático
- [ ] Conquistas e streak (dias seguidos, total de pizzas queimadas,
      primeiro Big Mac etc.)
- [ ] Meta acumulativa da semana: a pizza inteira (~2.500 kcal) como
      "chefão" que enche ao longo dos treinos
- [ ] Exportar treino em FIT/TCX e enviar para Strava/Apple Health/
      Health Connect
- [ ] Gráficos de histórico (kcal/semana, potência média, evolução)
- [ ] Alimentos personalizados (nome + kcal) e foto própria
- [ ] Modo "carrinho": um carrinho/bike 2D que anda conforme a potência,
      com subidas que mexem na resistência do rolo
- [ ] Desafios: queimar o cardápio inteiro, semana do Big Mac, duelo de
      kcal com um amigo por código compartilhado (sem servidor: troca de
      arquivo/QR)
- [ ] Temas e sons de celebração

### Fora de escopo (por enquanto)

- Mundo virtual 3D, avatares, corridas online, rede social própria,
  planos de treino de treinador, ANT+ (Bluetooth cobre o caso de uso;
  ANT+ em celular é limitado).

## 3. Telas

1. **Início** — botão grande "Pedalar", alimento do dia em destaque,
   streak, últimos treinos, status de conexão (rolo/cinta).
2. **Conectar** — lista de dispositivos FTMS e cintas encontrados,
   conectar/desconectar, lembrar último usado.
3. **Cardápio** — grade de alimentos com kcal e tempo estimado no seu
   ritmo; tocar escolhe o alvo. Filtro por tamanho (lanche, refeição,
   chefão).
4. **Pedalando** (tela principal) — alimento grande enchendo de cor
   (máscara de preenchimento de baixo para cima), kcal queimadas /
   faltam, potência atual + zona colorida, cadência, FC + zona,
   velocidade, tempo, distância. Botões: pausar, finalizar. No pós-MVP:
   controles ERG/inclinação.
5. **Celebração** — overlay ao completar o alimento: animação, nome,
   kcal, botão "próximo alimento" ou continuar acumulando.
6. **Resumo** — números do treino, alimentos queimados, salvar,
   compartilhar card.
7. **Histórico** — lista de treinos, detalhe por treino, totais da
   semana/mês, conquistas.
8. **Perfil/Configurações** — peso, idade, FTP, FC máxima, unidades,
   som de celebração, manter tela acesa.

## 4. Cálculos

### Calorias (o coração do app)

A energia mecânica gerada no pedal é medida com precisão pelo rolo:

```
energia (kJ) = Σ potência (W) × tempo (s) / 1000
```

O corpo humano converte comida em pedalada com eficiência de ~20–25%.
Com 25%, a conta fecha numa equivalência famosa e fácil de explicar:

```
kcal queimadas ≈ kJ gerados        (eficiência de 25%)
```

Ex.: 30 min a 150 W médios = 270 kJ ≈ **270 kcal** — um pedaço de pizza
e meio. É a mesma aproximação que ciclocomputadores usam, e é honesta:
vem da potência real, não de chute por FC.

- Ajuste fino opcional: fator de eficiência configurável (20–25%) no
  perfil. Padrão 25% (kJ = kcal).
- Peso/idade entram para estimativas secundárias (ex.: tempo estimado
  para queimar o alimento, zonas) e para o modo sem rolo no futuro.
- Pausas não contam: só soma com potência > 0 e treino ativo.

### Zonas de potência (baseadas no FTP)

| Zona | Nome | % do FTP |
|---|---|---|
| Z1 | Recuperação | < 55% |
| Z2 | Resistência | 56–75% |
| Z3 | Tempo | 76–90% |
| Z4 | Limiar | 91–105% |
| Z5 | VO2 máx | 106–120% |
| Z6 | Anaeróbica | > 120% |

Cor da zona pinta o número da potência e a borda da tela.

### Zonas cardíacas (baseadas na FC máxima)

| Zona | % da FC máx |
|---|---|
| Z1 | 50–60% |
| Z2 | 60–70% |
| Z3 | 70–80% |
| Z4 | 80–90% |
| Z5 | 90–100% |

FC máxima: informada no perfil ou estimada por `220 − idade`.

## 5. Catálogo inicial de alimentos

Valores aproximados, só para a brincadeira ficar justa. Editável no
futuro (alimentos personalizados no pós-MVP).

| Alimento | kcal | Categoria |
|---|---|---|
| Cookie | 120 | Lanche |
| Pão de queijo | 140 | Lanche |
| Coxinha | 180 | Lanche |
| Donut | 260 | Lanche |
| Pedaço de pizza | 285 | Refeição |
| Batata frita média | 320 | Refeição |
| Açaí 500 ml com granola | 450 | Refeição |
| Big Mac | 550 | Refeição |
| Prato de feijoada | 700 | Refeição |
| Pizza inteira (8 pedaços) | 2.500 | Chefão da semana |

Referência de ritmo: a 150 W médios, são ~9 kcal/min — cookie em ~13 min,
Big Mac em ~1 h. A tela do cardápio mostra a estimativa com a potência
média recente do usuário.


## 6. Protocolo Bluetooth (FTMS + Heart Rate)

Tudo com protocolos padrão do Bluetooth SIG — é isso que faz o app
funcionar em qualquer rolo moderno, sem SDK de fabricante.

### Rolo: Fitness Machine Service (FTMS)

- **Serviço**: `0x1826` (Fitness Machine)
- **Indoor Bike Data**: característica `0x2AD2` (notify) — pacote com
  flags indicando quais campos vêm: velocidade instantânea, cadência,
  potência instantânea, distância total, resistência, energia total etc.
  É daqui que saem os números da tela.
- **Fitness Machine Feature**: `0x2ACC` (read) — o que o rolo suporta.
- **Fitness Machine Control Point**: `0x2AD9` (write + indicate) —
  comandos de controle (pós-MVP):
  - `0x00` Request Control (pedir o controle, sempre primeiro)
  - `0x01` Reset
  - `0x05` Set Target Power (ERG, potência alvo em W, int16)
  - `0x04` Set Target Resistance Level
  - `0x11` Set Indoor Bike Simulation Parameters (vento, inclinação %,
    rolamento, arrasto) — simulação de subida
  - `0x07` Start or Resume / `0x08` Stop or Pause
  - Resposta: `0x80` + opcode + resultado (`0x01` sucesso)
- **Fitness Machine Status**: `0x2ADA` (notify) — mudanças de estado
  feitas no rolo.

Cuidados de implementação:

- O pacote `0x2AD2` é de tamanho variável: ler as flags (uint16) e
  consumir os campos na ordem da especificação. Escrever o parser com
  testes unitários usando pacotes gravados do ThinkRider XX Pro.
- Velocidade vem em unidades de 0,01 km/h; cadência em 0,5 rpm;
  potência em W (int16). Conferir na especificação FTMS.
- Alguns rolos só transmitem com o pedal girando e param de notificar
  parado: tratar "sem pacote há > 3 s" como potência 0 / pausado.
- Reconexão automática se o Bluetooth cair no meio do treino, sem perder
  o acumulado.

### Cinta cardíaca: Heart Rate Service

- **Serviço**: `0x180D` (Heart Rate)
- **Heart Rate Measurement**: `0x2A37` (notify) — flags + bpm (uint8 ou
  uint16 conforme flag). Simples e universal.

### Permissões

- Android: `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT` (12+) e localização nas
  versões antigas.
- iOS: `NSBluetoothAlwaysUsageDescription` no Info.plist.
- Desktop (macOS/Windows/Linux): BLE funciona via pacotes multiplataforma
  abaixo; validar por plataforma na fase 4.

## 7. Arquitetura sugerida (Flutter)

O projeto já nasce do template Flutter com todas as plataformas. Stack
proposta, simples de manter por uma pessoa:

- **BLE**: `flutter_blue_plus` (maduro, Android/iOS/macOS) — avaliar
  `universal_ble` se Windows/Linux virarem prioridade.
- **Estado**: `Riverpod` ou só `ValueNotifier`/`ChangeNotifier` no MVP.
  Não complicar: o app tem poucas telas e um fluxo de dados principal
  (pacotes BLE → estado do treino → UI).
- **Persistência local**: `drift` (SQLite tipado) ou `hive_ce`. Treinos,
  perfil e conquistas são poucos dados; qualquer um serve. Sem nuvem.
- **Gráficos**: `fl_chart` (histórico).
- **Card compartilhável**: renderizar widget em imagem
  (`RepaintBoundary` → PNG) + `share_plus`.
- **Tela acesa durante o pedal**: `wakelock_plus`.
- **Som de celebração**: `audioplayers` com um som curto embutido.

### Estrutura de pastas

```
lib/
  main.dart
  app.dart                  # tema, rotas
  core/
    ble/
      ftms_service.dart     # scan/conexão do rolo, parser 0x2AD2
      ftms_control.dart     # comandos 0x2AD9 (ERG, inclinação)
      heart_rate_service.dart
    models/
      perfil.dart           # peso, idade, FTP, FC máx
      alimento.dart         # catálogo
      treino.dart           # resumo + amostras
      amostra.dart          # ponto no tempo (W, rpm, bpm, km/h)
    calc/
      calorias.dart         # kJ -> kcal, integração da potência
      zonas.dart            # zonas de potência e FC
    db/
      banco.dart            # drift/hive: treinos, perfil, conquistas
  features/
    inicio/
    conectar/
    cardapio/
    pedalando/              # tela principal + alimento enchendo
    resumo/
    historico/
    perfil/
  widgets/
    alimento_progresso.dart # imagem cinza -> colorida por máscara
    numero_grande.dart
assets/
  alimentos/                # ilustrações (cinza gerado por filtro)
  sons/
docs/
  PLANO.md                  # este arquivo
```

### Modelo de dados local

- **Perfil**: pesoKg, idade, ftpW, fcMax, eficiencia (0.25), unidades.
- **Alimento**: id, nome, kcal, categoria, imagem, personalizado (bool).
- **Treino**: id, inicio, fim, duracaoAtivaSeg, distanciaKm,
  potenciaMediaW, potenciaMaxW, fcMedia, fcMaxTreino, kcal,
  alimentosQueimados (lista de ids), alvoId.
- **Amostra** (1/s durante o treino, opcional guardar todas): treinoId,
  tSeg, potenciaW, cadenciaRpm, fcBpm, velocidadeKmh. Guardar amostras
  permite gráfico do treino e exportação FIT/TCX no futuro; comprimir
  descartando repetidas se o banco crescer.
- **Conquista**: id, desbloqueadaEm.

### Alimento enchendo de cor (o visual principal)

- Ilustração colorida do alimento (PNG/SVG com fundo transparente).
- Versão cinza gerada em tempo real com `ColorFilter` de saturação 0 —
  não precisa de dois arquivos.
- Preenchimento de baixo para cima: `ClipRect` com altura proporcional
  ao progresso sobre a versão colorida, cinza por trás. Animar suave
  entre atualizações (o progresso anda devagar; interpolar é fácil).
- Ao passar de 100%: celebração e o próximo alimento entra na fila,
  com o excedente já contando para ele.

## 8. Roadmap em fases

### Fase 0 — Fundação (1 fim de semana)

- [ ] README e este plano no repo (feito)
- [ ] Licença MIT (`LICENSE`)
- [ ] Limpar o template (tirar o contador), tema escuro, nome/ícone
- [ ] Permissões Bluetooth Android/iOS

### Fase 1 — Conectar e ver números (o coração)

- [ ] Scan BLE filtrando serviço `0x1826`, lista de rolos
- [ ] Conectar e assinar `0x2AD2`; parser com testes
- [ ] Tela de pedal crua: W, rpm, km/h, tempo
- [ ] Cinta cardíaca `0x180D/0x2A37`
- [ ] Reconexão automática e "lembrar último rolo"
- [ ] **Teste real no ThinkRider XX Pro**: pedalar e conferir os números
      contra o app do fabricante/Zwift

### Fase 2 — Queimar comida (a alma)

- [ ] Perfil (peso, idade, FTP, FC máx)
- [ ] Catálogo de alimentos + tela de cardápio
- [ ] Cálculo de calorias (kJ ≈ kcal) e zonas
- [ ] Alimento enchendo de cor + celebração + fila de alimentos
- [ ] Pausar/finalizar, resumo do treino
- [ ] Salvar treino local + histórico simples

### Fase 3 — MVP público (v0.1)

- [ ] Card compartilhável
- [ ] Polimento visual, ícone, tela de início com streak
- [ ] Build Android/iOS, testar em aparelho real
- [ ] Release no GitHub com APK e instruções; pedir teste de quem tem
      outros rolos (Wahoo, Tacx, Elite...)

### Fase 4 — Controle e diversão (v0.2+)

- [ ] ERG e inclinação via `0x2AD9`
- [ ] Intervalados simples
- [ ] Conquistas, chefão da semana, gráficos
- [ ] Exportar FIT/TCX, Strava, Apple Health/Health Connect
- [ ] Modo carrinho, desafios, alimentos personalizados
- [ ] Builds desktop (macOS/Windows/Linux) validados com BLE

## 9. Critérios de aceite do MVP

1. Com o rolo já conhecido, do abrir o app ao primeiro watt na tela em
   **menos de 10 segundos**.
2. Potência/cadência/velocidade batem com um app de referência no mesmo
   rolo (diferença só de arredondamento/atraso).
3. Calorias do resumo conferem com a conta manual (potência média ×
   tempo ativo).
4. Completar um alimento dispara a celebração uma única vez e o
   excedente conta para o próximo.
5. Fechar o app no meio do treino não perde o treino salvo anterior;
   queda de Bluetooth reconecta sem zerar o acumulado.
6. Funciona sem internet e sem conta, do início ao fim.
7. Histórico mostra os treinos salvos após reiniciar o app.

## 10. Ideias malucas para depois

- **Modo carrinho**: um carrinho 2D corre conforme sua potência; subida
  no percurso aumenta a resistência real do rolo (simulação FTMS).
  Chegar no fim = queimar o alimento da fase.
- **Chefão pizza**: a pizza inteira leva a semana; cada treino morde um
  pedaço, com animação da fatia sumindo.
- **Cardápio do dia gerado**: o app sugere o alvo com base no seu tempo
  disponível ("tem 30 min? Queima a coxinha").
- **Duelo por QR**: dois amigos, mesmo alimento, quem queima primeiro —
  troca de resultado por QR code, sem servidor.
- **Modo "ontem eu comi"**: você registra o que comeu e o app monta a
  fila de queima do dia seguinte.
- **Som de frigideira** conforme a zona de potência sobe. Porque sim.

---

*Plano escrito para dar continuidade: cada fase é um conjunto de tarefas
pequenas e testáveis. Comece pela Fase 1 — ver o primeiro watt na tela é
o que destrava todo o resto.*
