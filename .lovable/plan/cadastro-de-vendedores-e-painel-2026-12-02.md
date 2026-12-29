# Cadastro de vendedores e painel

## O que será entregue
- Nova área **Vendedores** no painel, visível apenas para gestores.
- Cadastro de vendedor com nome, e-mail e senha temporária, com validações e mensagens claras.
- Lista da equipe com nome, e-mail, perfil e data de cadastro.
- Painel com saudação e identificação do perfil conectado, mantendo solicitações, propostas, pedidos e recebimentos.
- Vendedores sem permissão de gestão não poderão cadastrar outros acessos, mesmo chamando a função diretamente.

## Detalhes técnicos
- Função de servidor protegida pela sessão e pela verificação do papel `admin` antes de usar o acesso administrativo.
- Criação da conta pelo backend, aproveitando o cadastro automático de perfil e papel `seller` já existente.
- Consultas de equipe limitadas e sem exposição de senhas ou chaves privadas.
- Testes para permissão de gestão, validação do cadastro e existência da nova rota.
- Verificação do fluxo no navegador com um gestor conectado, incluindo criação e aparecimento do vendedor na lista.
