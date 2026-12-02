# Finança — requisitos da V1

## Produto
Aplicativo Flutter para Android e iOS, interface premium, escura, sem emojis, anúncios, banners de demo ou funcionalidades falsas. Priorizar recursos gratuitos durante desenvolvimento e testes.

## Experiência
- Uso sem conta, com persistência local. Login opcional posterior e migração segura para sincronização em nuvem.
- Privacidade: ocultar valores por padrão na primeira abertura, com botão de olho global e preferência persistente. Configurações permitem desligar a ocultação padrão. Não ocultar apenas visualmente em capturas/alternador de apps sem avaliar proteções adicionais.
- Tema escuro e preferência de tema persistente em Android e iOS.
- Valores monetários completos em pt-BR (ex.: R$ 10.000.000,00), em uma linha, sem abreviação, corte, quebra ou rolagem horizontal. Adaptar tipografia e espaço dentro de limites legíveis; definir limites máximos suportados e testar em telas pequenas.
- Ícones vetoriais, margens, bordas e acessibilidade consistentes. Funcionalidades não prontas não devem simular funcionamento.

## Domínio financeiro
- Receitas e despesas: criar, editar, excluir, categorizar, datar e consultar histórico; resumo mensal pela data local.
- Cartões: múltiplos cartões, limite opcional, dia de fechamento e vencimento, compras e parcelas, fatura e histórico. Limite disponível calculado a partir das compras/ajustes conforme regras explícitas; nunca pedir número completo, CVV ou senha.
- Dívidas: credor, principal, parcelas, vencimento, juros opcionais, pagamentos e saldo remanescente.
- Metas e investimentos: aportes, patrimônio informado, progresso e relatórios, com distinção entre valores informados e rendimentos estimados.
- Aritmética monetária em centavos inteiros ou decimal exato; testes para arredondamento, valores grandes e negativos.

## Persistência e segurança
- Repositórios de dados desacoplados da interface; banco local com migrações e identificadores estáveis.
- Autenticação opcional e sincronização remota planejadas, com regras de acesso por usuário, resolução de conflitos e proteção contra duplicação ao vincular conta.
- Modo visitante não tem backup remoto: informar essa condição discretamente em Configurações, sem banners.
- Não ativar serviços pagos sem autorização.

## Ordem de implementação
1. Bootstrap Flutter, tema, navegação e componentes monetários com testes de layout.
2. Banco local e CRUD de receitas e despesas; totais mensais.
3. Cartões, faturas, parcelamentos e dívidas.
4. Privacidade global e configurações persistentes.
5. Login opcional e sincronização; testes de migração e segurança.
6. Metas, investimentos e relatórios.

## Critérios de aceite
- Dados sobrevivem ao fechamento do app.
- Todas as ações visíveis funcionam; nenhuma tela exibe dados fictícios como reais.
- Valores monetários não ultrapassam componentes nos tamanhos de tela suportados.
- Ocultação por padrão e preferência persistente funcionam após reinício.
- Cálculos são reproduzíveis e cobertos por testes.
