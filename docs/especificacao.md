# Frevo — especificação da linguagem

## Decisões

| Questão | Decisão | Por quê |
|---|---|---|
| Propósito | Geral, pensada para o ensino de programação | Nenhuma construção é presa a um domínio: variáveis, condicional, laços, funções e listas servem a qualquer programa. O público motiva o vocabulário, que é o falar pernambucano já conhecido por quem aprende, e não restringe o que dá para escrever. |
| Paradigma | Imperativo | É o modelo de "faça isto, depois aquilo" que se ensina primeiro. O interpretador será um ambiente de variáveis mais um laço sobre comandos. |
| Sistema de tipos | Estático, com anotação obrigatória | O erro aparece antes de rodar, com uma mensagem que o professor lê em sala. Custa um type checker; dispensa inferência. |
| Inspiração sintática | Python | Sintaxe de superfície enxuta, comentário com `#`. Os blocos fecham com `cabousse` em vez de indentação, o que mantém a gramática livre de contexto. |

## Tipos

| Tipo | Nome | Literal |
|---|---|---|
| Inteiro | `Numero` | `42` |
| Real | `Quebrado` | `1.75` |
| String | `Prosa` | `"oxe"` |
| Booleano | `Certeza` | `Certo`, `Errado` |
| Lista | `Ruma de T` | `[1, 2, 3]` |
| Sem valor | `Nadica` | só como retorno de função |

## Expressões

Lista fechada:

1. Literal: inteiro, real, string, booleano.
2. Variável.
3. Lista: `[e1, e2, …]`.
4. Chamada de função: `f(e1, e2, …)`.
5. Aritmética: `+`, `-`, `*`, `/`, `%` e `-` unário.
6. Comparação: `==`, `<`, `<=`, `>`, `>=`.
7. Lógica: `e`, `ou`, `nam`.
8. Parênteses.

## Comandos

Lista fechada:

1. Declaração: `Numero x = 0`. Pode repetir o nome de uma variável do mesmo escopo: a nova declaração substitui a anterior, inclusive o tipo.
2. Atribuição: `x = x + 1`.
3. Chamada de função: `espia(x)`.
4. Condicional: `se … então … sinão … cabousse`.
5. Laço condicional: `enquanto … faça … cabousse`.
6. Laço sobre lista: `pracada x em xs faça … cabousse`.
7. `poparrar` (sai do laço) e `segue` (próxima volta).
8. Definição de função: `função f(Numero x) -> Numero … cabousse`, só no nível de topo. A função vale da definição em diante e dentro do próprio corpo (recursão); o corpo só enxerga os parâmetros. Duas funções com o mesmo nome são erro.
9. Retorno: `devolve e`.
10. Importação: `traz Matematica` (módulo da biblioteca padrão) ou `traz "arquivo.frevo"` (arquivo local), só no nível de topo.

## Execução

As regras formais estão em [tipos.md](tipos.md) e [semantica.md](semantica.md). As decisões perceptíveis ao rodar um programa:

| Questão | Decisão |
|---|---|
| Ordem | O programa inteiro é checado antes de rodar. Com erro de tipo, nenhuma linha executa. |
| `Numero` | Inteiro sem limite de tamanho. |
| `/` e `%` | Em `Numero`, `/` arredonda para baixo (`7 / 2` é 3, `-7 / 2` é -4) e `%` dá o resto correspondente (`7 % 2` é 1, `-7 % 2` é 1, como em Python). `%` só aceita `Numero`. Em `Quebrado`, `/` é divisão real. Divisão ou resto por zero é erro. |
| Misturar `Numero` e `Quebrado` | Erro de tipo: `1 + 2.5` não é aceito. |
| `e`, `ou` | O lado direito só é avaliado se o esquerdo não decidir o resultado. |
| Escopo | Declaração dentro de `se`, `enquanto`, `pracada` ou função vale até o `cabousse`; atribuição muda a variável de fora. Declarar de novo o mesmo nome é permitido e esconde o anterior. |
| Função | Vale da definição para baixo (e dentro dela mesma, para recursão). O corpo enxerga só os parâmetros. Se não é `Nadica`, todo caminho termina em `devolve`; se é `Nadica`, não usa `devolve` e termina no `cabousse`. |
| `pracada` | A ruma é lida uma vez, antes da primeira volta. |
| `Ruma` | Listas são imutáveis: `bota` e `tira` devolvem uma nova `Ruma` sem alterar a original. |
| `traz` | Só no nível de topo. Para módulos da stdlib (`Matematica`, `Texto`), repetir `traz` do mesmo módulo é permitido e o módulo vale para o programa inteiro dali em diante. Para arquivos `.frevo`, o caminho é relativo ao arquivo atual, incorpora no ponto do `traz` as funções e os `traz` de módulo daquele arquivo no espaço global (sem executar comandos soltos do topo), evita duplicação em importação em diamante e rejeita ciclos. |

## Núcleo e biblioteca padrão

Entra no núcleo o que precisa de sintaxe própria ou muda o fluxo de execução (`traz` entra como palavra reservada porque carrega módulos/arquivos no nível de topo antes da checagem). Todo o resto é função comum: não reserva palavra, não aumenta a gramática e pode crescer sem mexer no parser.

### Prelude (disponível sem `traz`)

| Função | O que faz |
|---|---|
| `espia(x)` | Escreve um valor de qualquer tipo na tela e pula a linha. |
| `pergunta(texto)` | Mostra o texto e lê uma linha do teclado como `Prosa`. Sem entrada, é erro de execução. |
| `encanga(a, b)` | Junta duas `Prosa`. |
| `quantoTem(xs)` | Tamanho de uma `Ruma` (itens) ou de uma `Prosa` (caracteres Unicode: `"ação"` tem 4). |
| `bota(xs, x)` | Devolve uma nova `Ruma` com `x` acrescentado ao fim. |
| `tira(xs)` | Devolve uma nova `Ruma` sem o último item. Em ruma vazia, é erro de execução. |
| `pega(xs, i)` | Devolve o item no índice `i` (começando em 0). Índice fora dos limites é erro de execução. |
| `aplica(xs, f)` | Aplica a função `f` a cada item de `xs` e devolve a nova `Ruma` (`map`). |
| `enxuga(xs, inicial, f)` | Reduz `xs` da esquerda para a direita a partir de `inicial` usando `f(acumulador, item)` (`fold`). |

`aplica` e `enxuga` recebem o **nome** de uma função com assinatura fixa já definida no programa ou trazida da stdlib — não há funções anônimas (lambdas) nem closures. Nenhuma das nove funções do prelude é palavra reservada, mas esses nomes não podem ser usados para uma função do programa.

### Módulos importáveis com `traz`

Módulos opcionais só ficam disponíveis depois do `traz`, e esse efeito vale para o programa inteiro — inclusive quando o `traz` vem dentro de um arquivo `.frevo` importado. Quando nenhum arquivo do programa traz um módulo, aqueles nomes ficam livres para funções próprias.

**`traz Matematica`**

| Função | Assinatura | O que faz |
|---|---|---|
| `raiz(q)` | `(Quebrado) -> Quebrado` | Raiz quadrada; erro de execução se `q < 0`. |
| `potencia(a, b)` | `(Quebrado, Quebrado) -> Quebrado` | `a` elevado a `b`; erro de execução se indefinido ou fora da faixa (ex.: `0` elevado a negativo, base negativa com expoente fracionário ou resultado infinito). |
| `arredonda(q)` | `(Quebrado) -> Numero` | Arredonda para o inteiro mais próximo (empate para o par, como `round` do Python). |
| `chao(q)` | `(Quebrado) -> Numero` | Maior inteiro menor ou igual a `q`. |
| `teto(q)` | `(Quebrado) -> Numero` | Menor inteiro maior ou igual a `q`. |
| `absoluto(q)` | `(Quebrado) -> Quebrado` | Valor absoluto de `q`. |

**`traz Texto`** (chamado `Texto` porque `Prosa` já é palavra reservada de tipo)

| Função | Assinatura | O que faz |
|---|---|---|
| `maiuscula(s)` | `(Prosa) -> Prosa` | Converte para letras maiúsculas. |
| `minuscula(s)` | `(Prosa) -> Prosa` | Converte para letras minúsculas. |
| `parte(s, sep)` | `(Prosa, Prosa) -> Ruma de Prosa` | Quebra `s` pelo separador `sep`; erro de execução se `sep` for `""`. |
| `troca(s, a, b)` | `(Prosa, Prosa, Prosa) -> Prosa` | Substitui todas as ocorrências de `a` por `b` em `s`. |
| `temTexto(s, sub)` | `(Prosa, Prosa) -> Certeza` | `Certo` se `sub` ocorre dentro de `s`, `Errado` caso contrário. |

## O que ficou de fora

O levantamento de vocabulário está em [lexico-linguagem-pernambucana.pdf](lexico-linguagem-pernambucana.pdf). Em relação a ele:

| Cortado | Motivo |
|---|---|
| `crava` (e `bota` como declaração) | A declaração começa pelo tipo; uma palavra para declarar seria redundante. `bota` entrou na stdlib como função de lista. |
| `pronto`, `ai`, `ensina`, `entrega`, `num` | O grupo fechou `cabousse`, `então`, `função`, `devolve` e `nam`. |
| `ousse` (senão-se), `arrudeia`, `visse` | Açúcar sintático: `se` aninhado e `enquanto` já resolvem. |
| Operadores em palavra (`mais`, `vez`) | Reservariam palavras comuns do cotidiano. |
| `!=`, indexação `xs[i]` | `nam (a == b)`, `pracada` e `pega(xs, i)` cobrem o uso; menos sintaxe para o parser. |
| Lambdas e closures | `aplica` e `enxuga` com nome de função resolvem alta ordem mantendo funções sem variáveis livres e evitando *lambda lifting* / *closure conversion* no TAC. |
| `Vaique`, `Massa`/`Aperreio`, bloco de teste | Tipos e recursos avançados, fora da primeira versão. |

As palavras reservadas mantêm o acento (`função`, `então`, `sinão`, `faça`), contra o filtro 2 do levantamento: o grupo preferiu a grafia correta em português, ao custo de exigir arquivo em UTF-8.
