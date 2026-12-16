# Frevo

Documentação de etapas do projeto da disciplina de Implementação de Linguagens de Programação, semestre 2026.2.

Este documento registra **o que precisou ser feito** em cada marco. É um registro de processo: descreve as atividades executadas e os artefatos gerados, não o conteúdo das escolhas. As decisões de projeto estão documentadas separadamente.

---

## Identificação

| Campo | Valor |
|---|---|
| Nome da linguagem | Frevo |
| Extensão de arquivo | `.frevo` |
| Linguagem de implementação (host) | Haskell |
| Estratégia de parsing | Parser combinators |
| Propósito | Geral |
| Paradigma | Imperativo |
| Sistema de tipos | Estático |
| Inspiração sintática | Python |

## Objetivo da linguagem

Frevo é uma linguagem de programação de propósito geral pensada para o **ensino de programação**, construída sobre o vocabulário e o modo de falar pernambucano.

A proposta parte da constatação de que a barreira inicial no aprendizado de programação não é apenas conceitual, mas linguística: as palavras-chave, os nomes de tipo e as mensagens de erro das linguagens de uso corrente estão em inglês e assumem vocabulário técnico prévio. Frevo substitui essa camada por termos que o estudante já domina antes de sentar no computador, de modo que o nome da construção ensine o conceito em vez de exigir que ele já seja conhecido.

A linguagem segue a tradição didática do Portugol quanto ao caráter pedagógico, adota tipagem estática para que o erro seja apresentado ao aluno antes da execução, e mantém sintaxe de superfície próxima a Python para que a transição posterior para uma linguagem de uso profissional seja de baixo atrito.

---

## Como usar

Requer GHC e Cabal, instalados pelo [GHCup](https://www.haskell.org/ghcup/). Testado com GHC 9.10.3, a mesma versão do CI.

```sh
cabal build all                                         # compila
cabal run Frevo -- examples/03_feira.frevo              # checa os tipos e executa o programa
cabal run Frevo -- examples/04_oficina.frevo            # exemplo com traz, stdlib, Ruma, aplica e enxuga
cabal run Frevo -- --ast examples/03_feira.frevo        # só imprime a AST do parser
cabal run Frevo -- --typed-ast examples/03_feira.frevo  # checa e imprime a AST tipada
cabal run Frevo -- -o saida.py examples/03_feira.frevo     # gera Python
cabal run Frevo -- --tac examples/05_bloco.frevo        # imprime o código de três endereços (TAC)
cabal run Frevo -- --tac-opt examples/05_bloco.frevo    # imprime o TAC otimizado
cabal run Frevo -- --cfg examples/05_bloco.frevo        # blocos básicos, sucessores e variáveis vivas
cabal run Frevo -- --run-tac-opt examples/05_bloco.frevo  # executa o TAC otimizado (--run-tac: sem otimizar)
cabal run Frevo -- --stats examples/05_bloco.frevo      # instruções no código e executadas, antes e depois
cabal test                                              # roda a suíte de testes
scripts/verificar.sh                                    # tudo o que o CI roda: build, testes, exemplos e lint
```

O Python é gerado a partir da AST tipada, e importa `frevo_runtime.py`. Em Linux/macOS, gere e execute assim:

```sh
cabal run Frevo -- -o saida.py examples/03_feira.frevo
PYTHONPATH=runtime python3 saida.py
```

No PowerShell:

```powershell
cabal run Frevo -- -o saida.py examples\03_feira.frevo
$env:PYTHONPATH = "$PWD\runtime"
python saida.py
```

Os testes de integração em `scripts/test_codegen.py`, executados por `scripts/verificar.sh` e pelo CI, comparam a saída, os erros e o código de saída do interpretador com os do Python gerado para os exemplos e casos de regressão.

O programa passa por quatro etapas, nesta ordem: parser, resolução de arquivos importados (`traz "..."`), checagem de tipos e execução (ou geração de Python, ou tradução para TAC). Um erro em qualquer uma delas mostra arquivo, linha e coluna (TAB conta como 8 colunas) e sai com código 1, e nada do programa roda se o carregamento, a sintaxe ou os tipos estiverem errados. Arquivo que não existe, que não está em UTF-8 ou que forma importação circular também sai com código 1, com uma mensagem própria.

| Etapa | Cabeçalho do erro | Exemplo |
|---|---|---|
| Sintaxe | `Oxe, num entendi essa parte:` | `cabousse` faltando |
| Tipos | `Vixe, os tipos num batem:` | `main.frevo, linha 2, coluna 1: era pra ser Numero, mas veio Prosa` |
| Execução | `Eita, deu ruim rodando o programa:` | `main.frevo, linha 2, coluna 1: divisão por zero` |

## Trabalhando com assistentes de IA

O contexto do projeto para qualquer assistente (Claude Code, Codex, Cursor, Copilot, Gemini…) está em [AGENTS.md](AGENTS.md). As regras ficam em [docs/regras/](docs/regras/) e os procedimentos (revisão de PR, guia de estudo) em [docs/procedimentos/](docs/procedimentos/). Se a sua ferramenta não lê `AGENTS.md` sozinha, peça para ela ler esse arquivo no começo da conversa.

## Decisões da Entrega 2

| Decisão | Escolha | Alternativa descartada |
|---|---|---|
| Estratégia de parsing | Parser combinators (Megaparsec), descida recursiva | Gerador (Happy/Alex): mais uma linguagem para aprender e erros piores |
| Classe da gramática | LL(1) no nível de tokens | LR: desnecessário, a gramática não tem recursão à esquerda depois da fatoração |
| Análise léxica | Integrada ao parser (scannerless) | Lexer separado: exigiria token com posição e instância de `Stream` |
| Precedência de operadores | Tabela declarativa (`makeExprParser`) | Uma função por nível: mesmo resultado, mais código |
| *Dangling else* | Todo bloco fecha com `cabousse` | Regra do "else mais próximo": deixa a ambiguidade na gramática |
| Fim de comando | Sem terminador | `;` ou quebra de linha significativa: mais uma regra para quem está aprendendo errar |
| Erros | Mensagem do Megaparsec com linha e coluna | Camada própria de mensagens: mais código sem exigência do enunciado |

A gramática está em [docs/gramatica.ebnf](docs/gramatica.ebnf) e a especificação em [docs/especificacao.md](docs/especificacao.md).

## Decisões da Entrega 3

| Decisão | Escolha | Alternativa descartada |
|---|---|---|
| Inferência | Nenhuma: tudo é anotado; checagem dirigida pela sintaxe, de baixo para cima, numa passada | Hindley-Milner: teoria e código demais para uma linguagem sem polimorfismo |
| Lista vazia `[]` | Modo de verificação `Γ ⊢ e ⇐ τ`, só para ela (bidirecional mínimo) | Tipo "lista de qualquer coisa": exigiria subtipagem ou unificação |
| Ambiente Γ | `ReaderT Env (Except TypeError)`; `local` dá o escopo léxico | Estado mutável: teria de desfazer cada declaração na saída do bloco |
| `espia` e `quantoTem` | Casos embutidos no type checker | Polimorfismo na linguagem: fora da primeira versão |
| Corpo de função | Enxerga só os parâmetros; a função vale da definição em diante | Enxergar as globais: aceitaria programa que trava (ver `docs/tipos.md`) |
| Todo caminho devolve | Análise conservadora (laço não conta) | Análise exata: exigiria decidir se o laço termina |
| Posição dos erros | Em cada comando (`SAt`, com arquivo, linha e coluna), anexada pelo parser | Posição em cada expressão: mexeria em todos os construtores da AST |
| Semântica | Big-step, com resultado `normal / poparrar / segue / devolve v` | Small-step: precisaria de contextos ou continuações; exceção do Haskell: esconde o fluxo |
| Ambiente de execução | Pilha de escopos em `StateT`, separada de Γ | Um mapa só: a declaração dentro do bloco não sumiria no `cabousse` |
| `Numero` | Inteiro sem limite (`Integer`), como o `int` do Python | `Int` de 64 bits: o literal e a conta davam a volta sem aviso |
| Divisão por zero | Erro de execução em `Numero` e em `Quebrado` | `Infinity` em `Quebrado`: ensina menos que a mensagem |
| `e` / `ou` | Curto-circuito | Avaliar os dois lados: `x == 0 ou 10 / x > 1` quebraria |
| Geração Python atual | Traduz diretamente a AST tipada; preserva o tipo de divisão e separa variáveis/funções | Traduzir a AST não tipada exigiria redescobrir essas decisões pelo nome |

As regras de tipagem estão em [docs/tipos.md](docs/tipos.md) e a semântica operacional em [docs/semantica.md](docs/semantica.md).

## Decisões da Entrega 4

| Decisão | Escolha | Alternativa descartada |
|---|---|---|
| Linguagem alvo | Python gerado da AST tipada, com runtime próprio | Gerar da AST sem tipos: `/` de `Numero` e de `Quebrado` viram operações diferentes |
| Representação intermediária | TAC com alfa-renomeação e uma unidade por função | Escopo de bloco no TAC: complicaria toda análise |
| `e` / `ou` no TAC | Saltos condicionais | Instrução booleana: quebraria o curto-circuito |
| Análises de fluxo de dados | Vivacidade (para trás) e propagação de constantes de Kildall (para frente) | *Reaching definitions*: mesmo efeito com mais trabalho |
| Otimizações | Propagação de constantes e cópias com folding; código morto; código inalcançável | Otimização de laço: difícil de argumentar que preserva o comportamento |
| Validação | Interpretador de TAC; testes comparam interpretador da AST, TAC e TAC otimizado | Medir tempo: ruído maior que o ganho em programas pequenos |

O TAC, as análises, as otimizações e os números de antes e depois estão em [docs/tac.md](docs/tac.md). As decisões das quatro entregas estão reunidas em [docs/decisoes.md](docs/decisoes.md).

## Extensões: importação, biblioteca padrão e alta ordem

| Decisão | Escolha | Alternativa descartada |
|---|---|---|
| Importação (`traz`) | `traz Modulo` (identificador) e `traz "arquivo.frevo"` (string), só no topo | Chamadas qualificadas (`Modulo.f()`): exigiria operador `.` na gramática, AST e checagem |
| Resolução de arquivos | Carregador dedicado (`Loader.hs`) entre parser e type checker, importando só funções e detectando ciclos/diamantes | I/O dentro do type checker e do interpretador: misturaria fases puras com sistema de arquivos |
| Módulos da stdlib | `Matematica` e `Texto` (com mapeamento direto para Python) | Chamar o módulo de `Prosa`: conflitaria com a palavra reservada de tipo |
| Manipulação de `Ruma` | `bota`, `tira` e `pega` imutáveis no prelude | Mutação in-place: introduziria *aliasing* no interpretador e na análise de fluxo de dados |
| Alta ordem (`aplica`, `enxuga`) | Passagem de nome de função sem lambdas nem `TFun` | Lambdas e closures: exigiria `TFun`, `VClosure`, *lambda lifting* e *closure conversion* no TAC |
| AST tipada | AST anotada com `Type` (`TypedAST.hs`), devolvida pelo type checker e consumida pelo interpretador | GADTs: exigiriam extensões avançadas e tipos existenciais; descartar os tipos obrigaria o tradutor TAC a re-inferi-los |

---

## Entrega 1: Definição da linguagem

Marco sem exigência de implementação. O produto é a especificação da linguagem e sua defesa oral.

### 1.1 Delimitação de propósito e público-alvo

Caracterização do público (iniciantes em programação), do contexto de uso (ensino, com o professor como usuário secundário) e da escolha de propósito geral contra propósito específico.

### 1.2 Definição de paradigma e modelo de tipagem

Escolha do paradigma e do modelo de tipagem, com antecipação das implicações de cada um sobre o interpretador a ser construído no terceiro marco.

### 1.3 Estudo da referência técnica

Análise de linguagem de referência com propósito pedagógico e tipagem estática comparáveis, para extrair o modelo de anotação de tipos, o formato de assinatura de função e a estratégia de delimitação de blocos.

### 1.4 Levantamento de vocabulário regional

Coleta ampla de expressões, verbos e interjeições do falar pernambucano, organizada por função sintática potencial em vez de por ordem alfabética.

### 1.5 Definição dos critérios de filtragem

Estabelecimento dos critérios que determinam se uma expressão levantada pode ou não se tornar lexema da linguagem, cobrindo restrições do analisador léxico, restrições de conjunto de caracteres, adequação de registro e custo de reserva de palavra.

### 1.6 Aplicação dos filtros e registro dos descartes

Passagem do vocabulário levantado pelos critérios definidos, com registro do motivo de descarte de cada expressão eliminada. O registro dos descartes é artefato de entrega, não subproduto.

### 1.7 Mapeamento de vocabulário para construções sintáticas

Associação de cada slot sintático da linguagem (declaração, condicional, laço, definição de função, retorno, entrada, saída) ao conjunto de candidatos aprovados nos filtros.

### 1.8 Fechamento da lista de expressões

Enumeração fechada das expressões suportadas: literais, variáveis, operações unárias e binárias, chamada de função, construção de coleção e indexação.

### 1.9 Fechamento da lista de comandos

Enumeração fechada dos comandos suportados diretamente pela linguagem, distinguindo o que é construção primitiva do que será função de biblioteca.

### 1.10 Delimitação da fronteira entre núcleo e biblioteca padrão

Definição explícita do corte entre o que a linguagem reconhece como construção sintática e o que é implementado como função da biblioteca padrão, com o critério do corte registrado.

### 1.11 Definição do sistema de tipos da primeira versão

Especificação dos tipos básicos e do tipo composto da primeira versão, incluindo os nomes de tipo na linguagem e o modelo de anotação (onde a anotação é obrigatória e onde o tipo é inferido).

### 1.12 Redação do banco de mensagens do compilador

Elaboração do vocabulário de erro por categoria de falha e dos textos de mensagem correspondentes, incluindo o formato de apresentação do erro ao aluno.

### 1.13 Escrita dos programas de exemplo

Produção dos três programas de exemplo exigidos, cobrindo em conjunto saída simples, controle de fluxo e uso da biblioteca padrão.

### 1.14 Nomeação da linguagem e definição da extensão

Escolha do nome da linguagem e da extensão de arquivo, necessários para nomear o repositório, os arquivos de exemplo e os artefatos subsequentes.

### 1.15 Montagem da apresentação

Preparação do material de apresentação no formato exigido (15 minutos de definição e 10 minutos de discussão) e ensaio cronometrado.

### 1.16 Preparação para a avaliação individual

Alinhamento entre os integrantes para que cada um consiga defender a totalidade das decisões do marco, e não apenas a parte que redigiu.

### 1.17 Versionamento

Publicação dos slides, dos programas de exemplo e dos documentos de especificação no repositório do grupo.

---

## Entrega 2: Gramática formal e parser

Marco de implementação. O produto é a gramática versionada, o parser funcional e a suíte de testes.

### 2.1 Preparação do repositório e do ambiente de build

Criação da estrutura de diretórios (`src/`, `test/`, `docs/`, `examples/`, `app/`), configuração do gerenciador de build com versão de compilador fixada, declaração das dependências de parsing e de teste, e verificação de que o ambiente compila de forma idêntica nas máquinas de todos os integrantes.

### 2.2 Redação da gramática formal

Escrita da gramática em EBNF e versionamento como arquivo em `docs/`. A gramática precede o código e funciona como contrato entre os integrantes que implementam módulos em paralelo.

### 2.3 Tratamento das construções críticas de ambiguidade

Resolução documentada da precedência e da associatividade dos operadores, e tratamento explícito do dangling else, com registro de como cada ambiguidade foi eliminada.

### 2.4 Declaração da estratégia de parsing

Registro formal da estratégia adotada e da classe de gramática correspondente, com a justificativa da escolha e as alternativas descartadas.

### 2.5 Definição da AST como tipo de dados

Implementação da árvore sintática abstrata como tipo de dados explícito da linguagem host, separada da gramática concreta. Elementos puramente sintáticos que não carregam semântica não aparecem na AST.

### 2.6 Implementação da camada léxica

Implementação do consumidor de espaço em branco e comentários, dos combinadores de lexema, do conjunto de palavras reservadas, do reconhecedor de identificadores e dos literais. Inclui o tratamento do conflito entre identificador e palavra reservada, e o tratamento de palavra reservada que é prefixo de identificador válido.

### 2.7 Implementação do parser de expressões

Construção do parser de expressões com tabela declarativa de precedência e associatividade, cobrindo operações unárias, binárias, chamada de função, literais de coleção e indexação.

### 2.8 Implementação do parser de comandos

Construção do parser de comandos e de blocos, cobrindo declaração, atribuição, condicional, laços, definição de função e retorno.

### 2.9 Integração e ponto de entrada

Montagem do parser completo do programa, com consumo de espaço inicial e exigência de fim de entrada, e implementação do executável de linha de comando que lê um arquivo e imprime a AST ou o erro.

### 2.10 Implementação da camada de reporte de erros

Rótulos em português nos parsers e ajuste da posição do erro de palavra reservada, para que a mensagem aponte linha e coluna do ponto exato da falha.

### 2.11 Suíte de testes: programas válidos

Escrita dos casos de programas sintaticamente válidos, com comparação estrutural contra a AST esperada. Verificar que o parse não falhou é insuficiente: o teste compara a árvore produzida.

### 2.12 Suíte de testes: programas inválidos

Escrita dos casos de rejeição obrigatória, cobrindo uso de palavra reservada como identificador, bloco sem terminador, operador sem operando e construções proibidas pela gramática.

### 2.13 Suíte de testes: casos de borda

Escrita dos casos de borda exigidos: arquivo vazio, expressões profundamente aninhadas geradas programaticamente, e prosa não fechada (a linguagem só tem comentário de linha).

### 2.14 Verificação dos erros com posição

Testes específicos que confirmam que o erro reportado aponta a linha e a coluna corretas, e não apenas que o parse falhou.

### 2.15 Validação dos programas de exemplo da Entrega 1

Execução do parser sobre os três programas de exemplo produzidos no primeiro marco, exigidos como aceitos pela checklist.

### 2.16 Redação do README

Documentação dos comandos de build, de execução e de teste na raiz do repositório, junto da tabela de decisões de projeto do marco.

### 2.17 Revisão da gramática contra a implementação

Conferência item a item entre o arquivo EBNF e o parser implementado, para garantir que a gramática versionada descreve o que o código de fato aceita.

### 2.18 Verificação final contra a checklist

Passagem explícita por cada item da checklist obrigatória do marco, com marcação de concluído ou pendente.

### 2.19 Preparação para a avaliação individual

Leitura cruzada do código entre os integrantes, de modo que cada um consiga explicar módulos que não escreveu.

---

## Entrega 3: Sistema de tipos e interpretador

Marco de implementação. O produto é o type checker, o interpretador, a documentação formal de ambos e os testes.

### 3.1 Divisão do trabalho

Separação do type checker em módulos com dono: ambiente e erros (`TypeEnv.hs`), expressões (`Infer.hs`), comandos e escopos (`Statement.hs`), e integração, stdlib, funções e programa inteiro (`TypeChecker.hs`).

### 3.2 Posição de origem na AST

Decisão de onde guardar linha e coluna para os erros de tipo e de execução, e alteração do parser e dos testes de AST para carregá-las.

### 3.3 Ambiente de tipos e erros

Definição de Γ (variáveis, funções, tipo de retorno e se se está dentro de um laço), da mônada de checagem e de um construtor de erro por regra violada.

### 3.4 Regras de tipagem de expressões e de comandos

Implementação das regras de cada construção, do escopo léxico com sombreamento, das funções (assinatura, escopo do corpo, retorno em todo caminho) e da stdlib.

### 3.5 Mensagens de erro

Tradução de cada erro de tipo e de execução para uma mensagem em português, com linha, coluna e tipo esperado × encontrado.

### 3.6 Documentação formal dos tipos

Regras em notação de julgamentos (`Γ ⊢ e : τ`) para todas as construções, com a correspondência para o código e a discussão de soundness, em `docs/tipos.md`.

### 3.7 Interpretador

Avaliação sobre a AST com ambiente de execução separado do ambiente de tipos, desvio de fluxo (`poparrar`, `segue`, `devolve`), stdlib e erros de execução.

### 3.8 Documentação formal da semântica

Semântica operacional big-step, com a justificativa da escolha e a tabela regra ↔ código, em `docs/semantica.md`.

### 3.9 Integração no executável

Ligação parser → checagem → execução no executável, que só roda o programa depois que ele passa na checagem inteira.

### 3.10 Testes

Testes de aceitação e de rejeição da checagem, com posição; testes de cada construção no interpretador, com entrada e saída simuladas; erros de execução; e a saída exata dos três programas de exemplo.

### 3.11 Verificação final contra a checklist

Passagem explícita por cada item da checklist do marco.

---

## Entrega 4: Geração de código e otimização

Marco de implementação. O produto é a geração de código para a linguagem alvo, a representação intermediária, as análises de fluxo de dados, as otimizações e a evidência de que elas preservam o comportamento.

### 4.1 Geração de Python

Tradução da AST tipada para Python, com um runtime que concentra as diferenças entre as duas linguagens, e teste que compara o interpretador com o Python gerado.

### 4.2 Tradução para TAC

Definição das instruções de três endereços e tradução de cada construção, com temporários e labels sem colisão, curto-circuito por saltos e uma unidade por função.

### 4.3 Blocos básicos e CFG

Divisão do TAC em blocos pelo algoritmo dos líderes e montagem do grafo de fluxo de controle.

### 4.4 Análises de fluxo de dados

Vivacidade e propagação de constantes global, com reticulado, função de transferência e argumento de terminação documentados.

### 4.5 Otimizações

Propagação de constantes e cópias com constant folding, eliminação de código morto e de código inalcançável, cada uma com o argumento de preservação de comportamento.

### 4.6 Evidência e testes

Interpretador de TAC com contagem de instruções, medidas de antes e depois nos exemplos e testes de equivalência entre o interpretador da AST, o TAC e o TAC otimizado.

### 4.7 Documento final

Consolidação das decisões das quatro entregas em `docs/decisoes.md`.

---

## Artefatos por marco

| Marco | Artefato | Local |
|---|---|---|
| Entrega 1 | Especificação da linguagem | `docs/` |
| Entrega 1 | Registro de vocabulário e descartes | `docs/` |
| Entrega 1 | Programas de exemplo | `examples/` |
| Entrega 2 | Gramática formal em EBNF | `docs/` |
| Entrega 2 | AST, camada léxica e parser | `src/` |
| Entrega 2 | Executável de linha de comando | `app/` |
| Entrega 2 | Suíte de testes | `test/` |
| Entrega 2 | Instruções de build, execução e teste | `README.md` |
| Entrega 3 | Regras de tipagem e soundness | `docs/tipos.md` |
| Entrega 3 | Semântica operacional | `docs/semantica.md` |
| Entrega 3 | Type checker e interpretador | `src/` |
| Entrega 3 | Testes da checagem e do interpretador | `test/` |
| Entrega 4 | Gerador de Python e runtime | `src/Frevo/CodeGen.hs`, `runtime/` |
| Entrega 4 | TAC, CFG, análises e otimizações | `src/Frevo/`, `docs/tac.md` |
| Entrega 4 | Testes de equivalência | `test/`, `scripts/test_codegen.py` |
| Entrega 4 | Documento final das decisões | `docs/decisoes.md` |

## Convenções de trabalho no repositório

| Item | Convenção |
|---|---|
| Repositório | Um único repositório Git por grupo |
| Branch principal | `main` sempre em estado que compila |
| Commits | Padrão Conventional Commits, pequenos e atômicos |
| Fluxo | Branch de feature com pull request; o CI valida build, testes, exemplos e lint |
| Histórico | Contribuição visível de todos os integrantes |
| Build | Nenhum artefato de build versionado |