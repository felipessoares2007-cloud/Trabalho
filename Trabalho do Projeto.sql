
-- 1. Criação do banco de dados e tabelas da Plataforma de Gestão de Eventos e Ingressos
 
DROP DATABASE IF EXISTS plataforma_eventos;
CREATE DATABASE plataforma_eventos
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
 
USE plataforma_eventos;
 
CREATE TABLE organizador (
    id_organizador INT AUTO_INCREMENT PRIMARY KEY,
    tipo_pessoa ENUM('PF', 'PJ') NOT NULL,
    documento VARCHAR(18) NOT NULL,
    nome VARCHAR(120) NOT NULL,
    email VARCHAR(120) NOT NULL,
    telefone VARCHAR(20) NOT NULL,
    CONSTRAINT uq_organizador_documento UNIQUE (documento),
    CONSTRAINT uq_organizador_email UNIQUE (email)
) ENGINE=InnoDB;
 
CREATE TABLE local (
    id_local INT AUTO_INCREMENT PRIMARY KEY,
    nome_local VARCHAR(120) NOT NULL,
    logradouro VARCHAR(150) NOT NULL,
    numero VARCHAR(20) NOT NULL,
    complemento VARCHAR(60) NULL,
    bairro VARCHAR(80) NOT NULL,
    cidade VARCHAR(80) NOT NULL,
    estado CHAR(2) NOT NULL,
    cep VARCHAR(10) NOT NULL,
    capacidade_maxima INT NOT NULL,
    CONSTRAINT chk_local_capacidade CHECK (capacidade_maxima > 0)
) ENGINE=InnoDB;
 
CREATE TABLE evento (
    id_evento INT AUTO_INCREMENT PRIMARY KEY,
    id_organizador INT NOT NULL,
    id_local INT NOT NULL,
    titulo VARCHAR(150) NOT NULL,
    descricao TEXT NOT NULL,
    categoria VARCHAR(50) NOT NULL,
    data_inicio DATETIME NOT NULL,
    data_fim DATETIME NOT NULL,
    status ENUM('Agendado', 'Em Andamento', 'Encerrado', 'Cancelado') NOT NULL DEFAULT 'Agendado',
    CONSTRAINT fk_evento_organizador FOREIGN KEY (id_organizador)
        REFERENCES organizador (id_organizador)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_evento_local FOREIGN KEY (id_local)
        REFERENCES local (id_local)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_evento_datas CHECK (data_fim > data_inicio)
) ENGINE=InnoDB;
 
CREATE TABLE lote (
    id_lote INT AUTO_INCREMENT PRIMARY KEY,
    id_evento INT NOT NULL,
    nome_lote VARCHAR(80) NOT NULL,
    preco_unitario DECIMAL(10, 2) NOT NULL,
    qtd_total INT NOT NULL,
    qtd_disponivel INT NOT NULL,
    data_inicio_venda DATETIME NOT NULL,
    data_fim_venda DATETIME NOT NULL,
    CONSTRAINT fk_lote_evento FOREIGN KEY (id_evento)
        REFERENCES evento (id_evento)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT chk_lote_preco CHECK (preco_unitario >= 0.00),
    CONSTRAINT chk_lote_qtd_total CHECK (qtd_total > 0),
    CONSTRAINT chk_lote_qtd_disp CHECK (qtd_disponivel >= 0 AND qtd_disponivel <= qtd_total),
    CONSTRAINT chk_lote_periodo CHECK (data_fim_venda > data_inicio_venda)
) ENGINE=InnoDB;
 
CREATE TABLE participante (
    id_participante INT AUTO_INCREMENT PRIMARY KEY,
    nome_completo VARCHAR(120) NOT NULL,
    cpf CHAR(14) NOT NULL,
    email VARCHAR(120) NOT NULL,
    telefone VARCHAR(20) NOT NULL,
    data_cadastro DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_participante_cpf UNIQUE (cpf),
    CONSTRAINT uq_participante_email UNIQUE (email)
) ENGINE=InnoDB;
 
CREATE TABLE pedido (
    id_pedido INT AUTO_INCREMENT PRIMARY KEY,
    id_participante INT NOT NULL,
    data_pedido DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status ENUM('Pendente', 'Pago', 'Cancelado', 'Estornado') NOT NULL DEFAULT 'Pendente',
    taxa_servico DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    valor_total DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    CONSTRAINT fk_pedido_participante FOREIGN KEY (id_participante)
        REFERENCES participante (id_participante)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_pedido_taxa CHECK (taxa_servico >= 0.00),
    CONSTRAINT chk_pedido_valor CHECK (valor_total >= 0.00)
) ENGINE=InnoDB;
 
CREATE TABLE item_pedido (
    id_item_pedido INT AUTO_INCREMENT PRIMARY KEY,
    id_pedido INT NOT NULL,
    id_lote INT NOT NULL,
    quantidade INT NOT NULL,
    preco_unitario_momento DECIMAL(10, 2) NOT NULL,
    subtotal DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_item_pedido FOREIGN KEY (id_pedido)
        REFERENCES pedido (id_pedido)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT fk_item_lote FOREIGN KEY (id_lote)
        REFERENCES lote (id_lote)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT uq_pedido_lote UNIQUE (id_pedido, id_lote),
    CONSTRAINT chk_item_quantidade CHECK (quantidade > 0),
    CONSTRAINT chk_item_preco CHECK (preco_unitario_momento >= 0.00),
    CONSTRAINT chk_item_subtotal CHECK (subtotal >= 0.00)
) ENGINE=InnoDB;
 
CREATE TABLE pagamento (
    id_pagamento INT AUTO_INCREMENT PRIMARY KEY,
    id_pedido INT NOT NULL,
    metodo ENUM('PIX', 'Cartao de Credito', 'Boleto') NOT NULL,
    data_confirmacao DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    valor_liquidado DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_pagamento_pedido FOREIGN KEY (id_pedido)
        REFERENCES pedido (id_pedido)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT uq_pagamento_pedido UNIQUE (id_pedido),
    CONSTRAINT chk_pagamento_valor CHECK (valor_liquidado >= 0.00)
) ENGINE=InnoDB;
 
CREATE TABLE log_alteracao_preco (
    id_log INT AUTO_INCREMENT PRIMARY KEY,
    id_lote INT NOT NULL,
    preco_antigo DECIMAL(10, 2) NOT NULL,
    preco_novo DECIMAL(10, 2) NOT NULL,
    alterado_por VARCHAR(100) NOT NULL,
    data_alteracao DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_log_preco_lote FOREIGN KEY (id_lote)
        REFERENCES lote (id_lote)
        ON UPDATE CASCADE
        ON DELETE CASCADE
) ENGINE=InnoDB;
 
-- Índices adicionais obrigatórios (além das PKs e UNIQUEs)
CREATE INDEX idx_evento_data_status ON evento (data_inicio, status);
CREATE INDEX idx_pedido_participante ON pedido (id_participante);
 
-- Garantia de regra de negócio: soma de qtd_total dos lotes <= capacidade_maxima do local
DELIMITER $$
 
CREATE TRIGGER trg_validar_capacidade_lote_insert
BEFORE INSERT ON lote
FOR EACH ROW
BEGIN
    DECLARE v_capacidade INT;
    DECLARE v_soma_lotes INT;
 
    SELECT loc.capacidade_maxima
      INTO v_capacidade
      FROM evento ev
      JOIN local loc ON loc.id_local = ev.id_local
     WHERE ev.id_evento = NEW.id_evento;
 
    SELECT COALESCE(SUM(qtd_total), 0)
      INTO v_soma_lotes
      FROM lote
     WHERE id_evento = NEW.id_evento;
 
    IF (v_soma_lotes + NEW.qtd_total) > v_capacidade THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Soma das quantidades dos lotes ultrapassa a capacidade máxima do local.';
    END IF;
END$$
 
CREATE TRIGGER trg_validar_capacidade_lote_update
BEFORE UPDATE ON lote
FOR EACH ROW
BEGIN
    DECLARE v_capacidade INT;
    DECLARE v_soma_outros_lotes INT;
 
    SELECT loc.capacidade_maxima
      INTO v_capacidade
      FROM evento ev
      JOIN local loc ON loc.id_local = ev.id_local
     WHERE ev.id_evento = NEW.id_evento;
 
    SELECT COALESCE(SUM(qtd_total), 0)
      INTO v_soma_outros_lotes
      FROM lote
     WHERE id_evento = NEW.id_evento
       AND id_lote <> OLD.id_lote;
 
    IF (v_soma_outros_lotes + NEW.qtd_total) > v_capacidade THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Soma das quantidades dos lotes ultrapassa a capacidade máxima do local.';
    END IF;
END$$
 
DELIMITER ;


-- 2. Carga inicial coerente (10+ registros nas tabelas principais) + UPDATEs e DELETEs comentados
 
USE plataforma_eventos;
 
-- Organizadores (5)
INSERT INTO organizador (tipo_pessoa, documento, nome, email, telefone) VALUES
('PJ', '12.345.678/0001-90', 'Cultura Viva Produções', 'contato@culturaviva.com.br', '(11) 98888-1001'),
('PJ', '98.765.432/0001-11', 'Tech Summit Brasil', 'equipe@techsummit.com.br', '(11) 97777-2002'),
('PF', '123.456.789-01', 'Marina Almeida Palestras', 'marina@palestras.com.br', '(21) 96666-3003'),
('PJ', '45.678.901/0001-55', 'Arena Esportes & Eventos', 'arena@esportes.com.br', '(31) 95555-4004'),
('PF', '234.567.890-12', 'Rafael Costa Workshops', 'rafael@workshops.com.br', '(41) 94444-5005');
 
-- Locais (5)
INSERT INTO local (nome_local, logradouro, numero, complemento, bairro, cidade, estado, cep, capacidade_maxima) VALUES
('Auditório Central', 'Av. Paulista', '1000', 'Bloco A', 'Bela Vista', 'São Paulo', 'SP', '01310-100', 500),
('Centro de Convenções Sul', 'Av. das Nações Unidas', '14401', NULL, 'Chácara Santo Antônio', 'São Paulo', 'SP', '04794-000', 1200),
('Teatro Municipal Carioca', 'Praça Floriano', '50', NULL, 'Cinelândia', 'Rio de Janeiro', 'RJ', '20031-050', 400),
('Ginásio Olímpico Minas', 'Rua da Bahia', '2100', 'Portão 2', 'Lourdes', 'Belo Horizonte', 'MG', '30160-012', 2000),
('Espaço Criativo Curitiba', 'Rua XV de Novembro', '800', 'Sala 3', 'Centro', 'Curitiba', 'PR', '80060-000', 150);
 
-- Eventos (10 registros)
INSERT INTO evento (id_organizador, id_local, titulo, descricao, categoria, data_inicio, data_fim, status) VALUES
(1, 3, 'Noite do Jazz Clássico', 'Apresentação de quartetos de jazz nacional.', 'Show', '2026-12-10 20:00:00', '2026-12-10 23:00:00', 'Agendado'),
(2, 2, 'Conferência de Dados & IA', 'Palestras e painéis sobre arquitetura de dados e IA.', 'Palestra', '2026-12-15 09:00:00', '2026-12-15 18:00:00', 'Agendado'),
(3, 1, 'Liderança em Equipes Ágeis', 'Encontro prático sobre gestão de pessoas e produto.', 'Palestra', '2026-11-05 14:00:00', '2026-11-05 17:30:00', 'Encerrado'),
(4, 4, 'Copa Metropolitana de Vôlei', 'Semifinais e final do campeonato metropolitano.', 'Esporte', '2026-12-20 10:00:00', '2026-12-20 19:00:00', 'Agendado'),
(5, 5, 'Workshop de SQL e Modelagem', 'Mão na massa com modelagem relacional e otimização.', 'Workshop', '2026-12-05 09:00:00', '2026-12-05 16:00:00', 'Agendado'),
(1, 1, 'Stand-Up Quinta Nobre', 'Noite de comédia com convidados especiais.', 'Show', '2026-11-30 20:30:00', '2026-11-30 22:30:00', 'Em Andamento'),
(2, 5, 'Bootcamp Engenharia de Dados', 'Imersão em pipelines e qualidade de dados.', 'Workshop', '2027-01-12 08:30:00', '2027-01-12 17:00:00', 'Agendado'),
(3, 3, 'Fórum de Inovação Pública', 'Debate sobre transformação digital nos serviços.', 'Palestra', '2027-01-20 13:00:00', '2027-01-20 18:00:00', 'Agendado'),
(4, 2, 'Maratona E-Sports Nacional', 'Torneio presencial com finais ao vivo.', 'Esporte', '2027-02-02 10:00:00', '2027-02-02 21:00:00', 'Agendado'),
(5, 1, 'Festival de Música Independente', 'Bandas independentes de vários estados.', 'Show', '2026-10-15 18:00:00', '2026-10-15 23:59:00', 'Cancelado');
 
-- Lotes (12 registros)
INSERT INTO lote (id_evento, nome_lote, preco_unitario, qtd_total, qtd_disponivel, data_inicio_venda, data_fim_venda) VALUES
(1, '1º Lote Plateia', 120.00, 200, 200, '2026-10-01 00:00:00', '2026-12-10 18:00:00'),
(1, 'Meia-Entrada Plateia', 60.00, 100, 100, '2026-10-01 00:00:00', '2026-12-10 18:00:00'),
(2, '1º Lote Geral', 250.00, 600, 600, '2026-10-10 00:00:00', '2026-12-14 23:59:00'),
(2, 'Lote VIP', 450.00, 150, 150, '2026-10-10 00:00:00', '2026-12-14 23:59:00'),
(3, 'Lote Único', 80.00, 250, 250, '2026-09-01 00:00:00', '2026-11-05 12:00:00'),
(4, 'Arquibancada', 50.00, 1200, 1200, '2026-10-15 00:00:00', '2026-12-20 09:00:00'),
(4, 'Quadra VIP', 140.00, 300, 300, '2026-10-15 00:00:00', '2026-12-20 09:00:00'),
(5, '1º Lote Workshop', 180.00, 100, 100, '2026-10-20 00:00:00', '2026-12-04 23:59:00'),
(6, 'Pista', 70.00, 300, 300, '2026-11-01 00:00:00', '2026-11-30 20:00:00'),
(7, '1º Lote Bootcamp', 320.00, 120, 120, '2026-11-10 00:00:00', '2027-01-11 23:59:00'),
(8, 'Inscrição Geral', 90.00, 250, 250, '2026-11-15 00:00:00', '2027-01-20 10:00:00'),
(9, 'Ingresso Dia', 110.00, 800, 800, '2026-11-20 00:00:00', '2027-02-02 09:00:00');
 
-- Participantes (10 registros)
INSERT INTO participante (nome_completo, cpf, email, telefone) VALUES
('Lucas Ferreira', '111.222.333-44', 'lucas.ferreira@email.com', '(11) 99111-0001'),
('Ana Beatriz Souza', '222.333.444-55', 'ana.souza@email.com', '(11) 99222-0002'),
('Carlos Eduardo Lima', '333.444.555-66', 'carlos.lima@email.com', '(21) 99333-0003'),
('Juliana Martins', '444.555.666-77', 'juliana.martins@email.com', '(31) 99444-0004'),
('Pedro Henrique Rocha', '555.666.777-88', 'pedro.rocha@email.com', '(41) 99555-0005'),
('Fernanda Oliveira', '666.777.888-99', 'fernanda.oliveira@email.com', '(11) 99666-0006'),
('Gabriel Santos', '777.888.999-00', 'gabriel.santos@email.com', '(21) 99777-0007'),
('Camila Ribeiro', '888.999.000-11', 'camila.ribeiro@email.com', '(31) 99888-0008'),
('Thiago Mendes', '999.000.111-22', 'thiago.mendes@email.com', '(41) 99999-0009'),
('Patrícia Gomes', '101.202.303-40', 'patricia.gomes@email.com', '(11) 99010-0010');
 
-- Pedidos (10 registros)
INSERT INTO pedido (id_participante, status, taxa_servico, valor_total) VALUES
(1, 'Pago', 24.00, 264.00),
(2, 'Pago', 20.00, 270.00),
(3, 'Pendente', 12.00, 132.00),
(4, 'Pago', 10.00, 110.00),
(5, 'Cancelado', 18.00, 198.00),
(6, 'Pago', 36.00, 486.00),
(7, 'Pago', 14.00, 154.00),
(8, 'Pendente', 25.60, 345.60),
(9, 'Estornado', 9.00, 99.00),
(10, 'Pago', 11.00, 121.00);
 
-- Itens de Pedido (12 registros)
INSERT INTO item_pedido (id_pedido, id_lote, quantidade, preco_unitario_momento, subtotal) VALUES
(1, 1, 2, 120.00, 240.00),
(2, 3, 1, 250.00, 250.00),
(3, 1, 1, 120.00, 120.00),
(4, 6, 2, 50.00, 100.00),
(5, 8, 1, 180.00, 180.00),
(6, 4, 1, 450.00, 450.00),
(7, 9, 2, 70.00, 140.00),
(8, 10, 1, 320.00, 320.00),
(9, 11, 1, 90.00, 90.00),
(10, 12, 1, 110.00, 110.00),
(1, 2, 1, 60.00, 60.00),
(2, 8, 1, 180.00, 180.00);
 
-- Ajusta estoque inicial conforme os itens inseridos na carga
UPDATE lote SET qtd_disponivel = qtd_disponivel - 3 WHERE id_lote = 1;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 1 WHERE id_lote = 2;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 1 WHERE id_lote = 3;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 2 WHERE id_lote = 6;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 2 WHERE id_lote = 8;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 1 WHERE id_lote = 4;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 2 WHERE id_lote = 9;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 1 WHERE id_lote = 10;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 1 WHERE id_lote = 11;
UPDATE lote SET qtd_disponivel = qtd_disponivel - 1 WHERE id_lote = 12;
 
-- Pagamentos para pedidos com status 'Pago'
INSERT INTO pagamento (id_pedido, metodo, data_confirmacao, valor_liquidado) VALUES
(1, 'PIX', '2026-11-01 10:15:00', 264.00),
(2, 'Cartao de Credito', '2026-11-02 15:30:00', 270.00),
(4, 'PIX', '2026-11-03 09:45:00', 110.00),
(6, 'Cartao de Credito', '2026-11-04 18:20:00', 486.00),
(7, 'Boleto', '2026-11-05 11:00:00', 154.00),
(10, 'PIX', '2026-11-06 16:10:00', 121.00);
 
-- ============================================================================
-- COMANDOS UPDATE E DELETE COMENTADOS (RESPEITANDO INTEGRIDADE REFERENCIAL)
-- ============================================================================
 
-- UPDATE 1: Atualiza o status de um evento cancelado e ajusta horário de outro evento agendado.
-- UPDATE evento SET status = 'Em Andamento' WHERE id_evento = 1 AND status = 'Agendado';
 
-- UPDATE 2: Atualiza o e-mail de contato de um participante respeitando UNIQUE.
-- UPDATE participante SET email = 'lucas.ferreira.novo@email.com' WHERE id_participante = 1;
 
-- DELETE 1: Remove um pedido 'Cancelado' que não possui pagamento vinculado.
-- (Pedido 5 está 'Cancelado' e não tem linha em `pagamento`; `item_pedido` tem ON DELETE CASCADE).
-- DELETE FROM pedido WHERE id_pedido = 5 AND status = 'Cancelado';
 
-- DELETE 2: Remove um evento que não possui pedidos/pagamentos associados (ex.: evento 10 cancelado).
-- Como o lote do evento 10 não foi vendido, a exclusão respeita RESTRICT nas tabelas filhas.
-- DELETE FROM evento WHERE id_evento = 10;
 
 
 
 
-- consultas analíticas comentadas (deve ser executado após 01, 02 e 03)
 
USE plataforma_eventos;
 
-- 1. INNER JOIN envolvendo 3 ou mais tabelas:
-- Objetivo: Listar pedidos pagos com nome do participante, título do evento, lote, quantidade e método de pagamento.
SELECT
    p.id_pedido,
    pa.nome_completo AS participante,
    e.titulo AS evento,
    l.nome_lote AS lote,
    ip.quantidade,
    ip.subtotal,
    pg.metodo AS metodo_pagamento
FROM pedido p
INNER JOIN participante pa ON pa.id_participante = p.id_participante
INNER JOIN item_pedido ip ON ip.id_pedido = p.id_pedido
INNER JOIN lote l ON l.id_lote = ip.id_lote
INNER JOIN evento e ON e.id_evento = l.id_evento
INNER JOIN pagamento pg ON pg.id_pedido = p.id_pedido
WHERE p.status = 'Pago'
ORDER BY p.id_pedido;
 
-- 2. LEFT JOIN para identificar registros sem correspondência (participantes sem pedidos):
-- Objetivo: Identificar participantes cadastrados que nunca realizaram nenhum pedido na plataforma.
SELECT
    pa.id_participante,
    pa.nome_completo,
    pa.email,
    p.id_pedido
FROM participante pa
LEFT JOIN pedido p ON p.id_participante = pa.id_participante
WHERE p.id_pedido IS NULL;
 
-- 3. LEFT JOIN para identificar registros sem correspondência (eventos sem vendas):
-- Objetivo: Identificar eventos que ainda não possuem nenhum ingresso vendido em itens de pedido.
SELECT
    e.id_evento,
    e.titulo,
    e.categoria,
    e.status,
    COUNT(ip.id_item_pedido) AS qtd_itens_vendidos
FROM evento e
LEFT JOIN lote l ON l.id_evento = e.id_evento
LEFT JOIN item_pedido ip ON ip.id_lote = l.id_lote
GROUP BY e.id_evento, e.titulo, e.categoria, e.status
HAVING COUNT(ip.id_item_pedido) = 0;
 
-- 4. Funções de agregação (COUNT, SUM, AVG) com GROUP BY:
-- Objetivo: Resumir por categoria de evento a quantidade de lotes, total de ingressos vendidos e preço médio do lote.
SELECT
    e.categoria,
    COUNT(DISTINCT l.id_lote) AS total_lotes,
    COALESCE(SUM(ip.quantidade), 0) AS total_ingressos_vendidos,
    ROUND(COALESCE(AVG(l.preco_unitario), 0), 2) AS preco_medio_lote
FROM evento e
LEFT JOIN lote l ON l.id_evento = e.id_evento
LEFT JOIN item_pedido ip ON ip.id_lote = l.id_lote
GROUP BY e.categoria
ORDER BY total_ingressos_vendidos DESC;
 
-- 5. Consulta combinando ordenação (ORDER BY), filtros de data e uso de Function criada:
-- Objetivo: Consultar eventos agendados/em andamento a partir de 2026-12-01, exibindo ocupação percentual via Function e ordenando por ocupação.
SELECT
    e.id_evento,
    e.titulo,
    e.data_inicio,
    e.status,
    fn_lotacao_percentual_evento(e.id_evento) AS ocupacao_percentual
FROM evento e
WHERE e.data_inicio >= '2026-12-01 00:00:00'
  AND e.status IN ('Agendado', 'Em Andamento')
ORDER BY ocupacao_percentual DESC, e.data_inicio ASC;
 

-- 3. Views, Functions, Stored Procedures e Triggers
 
USE plataforma_eventos;
 
-- ============================================================================
-- VIEWS (mínimo 2)
-- ============================================================================
 
-- 1. Resumo financeiro por evento (excluindo pedidos Cancelados ou Estornados)
CREATE OR REPLACE VIEW vw_resumo_financeiro_eventos AS
SELECT
    e.id_evento,
    e.titulo AS evento,
    o.nome AS organizador,
    COALESCE(SUM(CASE WHEN p.status IN ('Pendente', 'Pago') THEN ip.quantidade ELSE 0 END), 0) AS total_ingressos_vendidos,
    COALESCE(SUM(CASE WHEN p.status IN ('Pendente', 'Pago') THEN ip.subtotal ELSE 0.00 END), 0.00) AS receita_bruta,
    COALESCE(SUM(CASE WHEN p.status IN ('Pendente', 'Pago') THEN (ip.subtotal - p.taxa_servico) ELSE 0.00 END), 0.00) AS receita_liquida
FROM evento e
INNER JOIN organizador o ON o.id_organizador = e.id_organizador
LEFT JOIN lote l ON l.id_evento = e.id_evento
LEFT JOIN item_pedido ip ON ip.id_lote = l.id_lote
LEFT JOIN pedido p ON p.id_pedido = ip.id_pedido
GROUP BY e.id_evento, e.titulo, o.nome;
 
-- 2. Detalhe de ingressos por participante
CREATE OR REPLACE VIEW vw_detalhe_ingressos_participante AS
SELECT
    pa.id_participante,
    pa.nome_completo AS participante,
    pa.email,
    p.id_pedido,
    p.status AS status_pedido,
    e.id_evento,
    e.titulo AS evento,
    l.id_lote,
    l.nome_lote AS lote_adquirido,
    ip.quantidade,
    ip.subtotal
FROM participante pa
INNER JOIN pedido p ON p.id_participante = pa.id_participante
INNER JOIN item_pedido ip ON ip.id_pedido = p.id_pedido
INNER JOIN lote l ON l.id_lote = ip.id_lote
INNER JOIN evento e ON e.id_evento = l.id_evento;
 
-- ============================================================================
-- FUNCTIONS (mínimo 2)
-- ============================================================================
 
DELIMITER $$
 
-- 1. Calcula taxa de serviço: 10% até R$ 200,00 e 8% acima disso
CREATE FUNCTION fn_calcular_taxa_servico(valor_base DECIMAL(10, 2))
RETURNS DECIMAL(10, 2)
DETERMINISTIC
BEGIN
    DECLARE v_taxa DECIMAL(10, 2);
 
    IF valor_base <= 0 THEN
        RETURN 0.00;
    ELSEIF valor_base <= 200.00 THEN
        SET v_taxa = ROUND(valor_base * 0.10, 2);
    ELSE
        SET v_taxa = ROUND(valor_base * 0.08, 2);
    END IF;
 
    RETURN v_taxa;
END$$
 
-- 2. Retorna o percentual de ocupação atual do evento (ingressos vendidos / capacidade do local)
CREATE FUNCTION fn_lotacao_percentual_evento(p_id_evento INT)
RETURNS DECIMAL(5, 2)
READS SQL DATA
BEGIN
    DECLARE v_capacidade INT DEFAULT 0;
    DECLARE v_vendidos INT DEFAULT 0;
 
    SELECT loc.capacidade_maxima
      INTO v_capacidade
      FROM evento ev
      INNER JOIN local loc ON loc.id_local = ev.id_local
     WHERE ev.id_evento = p_id_evento;
 
    IF v_capacidade IS NULL OR v_capacidade <= 0 THEN
        RETURN 0.00;
    END IF;
 
    SELECT COALESCE(SUM(ip.quantidade), 0)
      INTO v_vendidos
      FROM lote l
      INNER JOIN item_pedido ip ON ip.id_lote = l.id_lote
      INNER JOIN pedido p ON p.id_pedido = ip.id_pedido
     WHERE l.id_evento = p_id_evento
       AND p.status IN ('Pendente', 'Pago');
 
    RETURN ROUND((v_vendidos / v_capacidade) * 100, 2);
END$$
 
-- ============================================================================
-- STORED PROCEDURES (mínimo 2)
-- ============================================================================
 
-- 1. Registra item no pedido validando período de venda e estoque disponível
CREATE PROCEDURE sp_registrar_item_pedido(
    IN p_id_pedido INT,
    IN p_id_lote INT,
    IN p_quantidade INT
)
BEGIN
    DECLARE v_preco DECIMAL(10, 2);
    DECLARE v_qtd_disp INT;
    DECLARE v_inicio_venda DATETIME;
    DECLARE v_fim_venda DATETIME;
    DECLARE v_subtotal DECIMAL(10, 2);
    DECLARE v_soma_itens DECIMAL(10, 2);
    DECLARE v_taxa DECIMAL(10, 2);
 
    IF p_quantidade IS NULL OR p_quantidade <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantidade deve ser maior que zero.';
    END IF;
 
    SELECT preco_unitario, qtd_disponivel, data_inicio_venda, data_fim_venda
      INTO v_preco, v_qtd_disp, v_inicio_venda, v_fim_venda
      FROM lote
     WHERE id_lote = p_id_lote;
 
    IF v_preco IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lote não encontrado.';
    END IF;
 
    IF NOW() < v_inicio_venda OR NOW() > v_fim_venda THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lote fora do período válido de venda.';
    END IF;
 
    IF v_qtd_disp < p_quantidade THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantidade indisponível no estoque do lote.';
    END IF;
 
    SET v_subtotal = ROUND(v_preco * p_quantidade, 2);
 
    INSERT INTO item_pedido (id_pedido, id_lote, quantidade, preco_unitario_momento, subtotal)
    VALUES (p_id_pedido, p_id_lote, p_quantidade, v_preco, v_subtotal)
    ON DUPLICATE KEY UPDATE
        quantidade = quantidade + p_quantidade,
        subtotal = ROUND((quantidade + p_quantidade) * preco_unitario_momento, 2);
 
    -- Recalcula taxa e valor total do pedido
    SELECT COALESCE(SUM(subtotal), 0.00)
      INTO v_soma_itens
      FROM item_pedido
     WHERE id_pedido = p_id_pedido;
 
    SET v_taxa = fn_calcular_taxa_servico(v_soma_itens);
 
    UPDATE pedido
       SET taxa_servico = v_taxa,
           valor_total = ROUND(v_soma_itens + v_taxa, 2)
     WHERE id_pedido = p_id_pedido;
END$$
 
-- 2. Cancela o pedido e devolve automaticamente a quantidade ao estoque dos lotes
CREATE PROCEDURE sp_cancelar_pedido(
    IN p_id_pedido INT
)
BEGIN
    DECLARE v_status_atual VARCHAR(20);
 
    SELECT status
      INTO v_status_atual
      FROM pedido
     WHERE id_pedido = p_id_pedido;
 
    IF v_status_atual IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Pedido não encontrado.';
    END IF;
 
    IF v_status_atual = 'Cancelado' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Pedido já se encontra cancelado.';
    END IF;
 
    -- Devolve estoque apenas se o pedido não estava previamente Cancelado ou Estornado
    IF v_status_atual IN ('Pendente', 'Pago') THEN
        UPDATE lote l
        INNER JOIN item_pedido ip ON ip.id_lote = l.id_lote
           SET l.qtd_disponivel = LEAST(l.qtd_total, l.qtd_disponivel + ip.quantidade)
         WHERE ip.id_pedido = p_id_pedido;
    END IF;
 
    UPDATE pedido
       SET status = 'Cancelado'
     WHERE id_pedido = p_id_pedido;
END$$
 
-- ============================================================================
-- TRIGGERS (mínimo 2)
-- ============================================================================
 
-- 1. Subtrai automaticamente qtd_disponivel após INSERT em item_pedido
CREATE TRIGGER trg_atualizar_estoque_apos_venda
AFTER INSERT ON item_pedido
FOR EACH ROW
BEGIN
    UPDATE lote
       SET qtd_disponivel = qtd_disponivel - NEW.quantidade
     WHERE id_lote = NEW.id_lote;
END$$
 
-- 2. Grava histórico em log_alteracao_preco sempre que preco_unitario for alterado
CREATE TRIGGER trg_auditoria_preco_lote
AFTER UPDATE ON lote
FOR EACH ROW
BEGIN
    IF OLD.preco_unitario <> NEW.preco_unitario THEN
        INSERT INTO log_alteracao_preco (
            id_lote,
            preco_antigo,
            preco_novo,
            alterado_por,
            data_alteracao
        ) VALUES (
            NEW.id_lote,
            OLD.preco_unitario,
            NEW.preco_unitario,
            CURRENT_USER(),
            NOW()
        );
    END IF;
END$$
 
DELIMITER ;
 
 
 
 -- 05_dtl_testes.sql
-- Testes transacionais (START TRANSACTION / COMMIT / ROLLBACK) de Procedures, Triggers e Views
 
USE plataforma_eventos;
 
-- Teste 1: Trigger de auditoria de preço (trg_auditoria_preco_lote)
START TRANSACTION;
UPDATE lote SET preco_unitario = 135.00 WHERE id_lote = 1;
SELECT * FROM log_alteracao_preco WHERE id_lote = 1;
ROLLBACK; -- Desfaz alteração para manter a base limpa; remova ROLLBACK se quiser persistir
 
-- Teste 2: Procedure sp_registrar_item_pedido + Trigger trg_atualizar_estoque_apos_venda
START TRANSACTION;
SELECT qtd_disponivel AS estoque_antes FROM lote WHERE id_lote = 1;
CALL sp_registrar_item_pedido(3, 1, 2);
SELECT qtd_disponivel AS estoque_depois FROM lote WHERE id_lote = 1;
SELECT id_pedido, taxa_servico, valor_total FROM pedido WHERE id_pedido = 3;
ROLLBACK;
 
-- Teste 3: Procedure sp_cancelar_pedido devolvendo estoque
START TRANSACTION;
SELECT qtd_disponivel AS estoque_antes_canc FROM lote WHERE id_lote = 1;
CALL sp_cancelar_pedido(3);
SELECT qtd_disponivel AS estoque_apos_canc FROM lote WHERE id_lote = 1;
SELECT id_pedido, status FROM pedido WHERE id_pedido = 3;
ROLLBACK;
 
-- Teste 4: Consulta nas Views e Functions
SELECT * FROM vw_resumo_financeiro_eventos;
SELECT * FROM vw_detalhe_ingressos_participante LIMIT 10;
SELECT fn_calcular_taxa_servico(150.00) AS taxa_ate_200, fn_calcular_taxa_servico(300.00) AS taxa_acima_200;
 