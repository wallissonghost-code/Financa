# Financa

Aplicativo de finanças pessoais para Android e iOS, com visual premium e automações determinísticas (sem IA).

## Objetivo
Gerenciar receitas, despesas, contas, orçamentos, metas e investimentos em uma única experiência mobile.

## MVP
- Dashboard: saldo, receitas, despesas, resultado do mês e evolução das metas.
- Lançamentos: receitas e despesas, categorias, contas, recorrências e parcelamentos.
- Orçamentos: limite por categoria e alertas de consumo.
- Investimentos: aportes, retiradas, saldo investido e metas mensais; rentabilidade somente com dados suficientes.
- Calendário: mês e horário locais, com competência configurável e lançamentos datados.
- Relatórios: filtros por mês, categoria e conta; exportação CSV.
- Privacidade: bloqueio por biometria/PIN, dados protegidos e sem credenciais no repositório.

## Regras de cálculo
- Saldo de caixa = saldo inicial + receitas confirmadas - despesas confirmadas + transferências líquidas (transferências internas não alteram o patrimônio total).
- Resultado mensal = receitas do mês - despesas do mês.
- Orçamento disponível = limite definido - despesas computadas na categoria.
- Progresso da meta = valor acumulado / valor-alvo (quando valor-alvo > 0).
- Aportes líquidos = aportes - retiradas; não confundir com valor de mercado ou lucro.
- Usar valores monetários em centavos inteiros, evitando erros de ponto flutuante.

## Tecnologia proposta
Flutter (Android e iOS), banco local SQLite e arquitetura preparada para sincronização futura. A escolha do backend e autenticação será definida antes da implementação de sincronização.

## Etapas
1. Estrutura Flutter, tema e navegação.
2. Modelos, persistência local e testes de cálculo.
3. Dashboard, lançamentos e orçamento.
4. Metas, investimentos e relatórios.
5. Segurança, testes e builds Android/iOS.

> O app começa com lançamentos manuais. Integração bancária e cotações exigem provedores externos e serão tratadas separadamente.
