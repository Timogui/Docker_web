CREATE TABLE IF NOT EXISTS produits (
    id          SERIAL PRIMARY KEY,
    nom         VARCHAR(100) NOT NULL,
    categorie   VARCHAR(50),
    prix        NUMERIC(10,2),
    stock       INTEGER DEFAULT 0,
    cree_le     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS logs_app (
    id          SERIAL PRIMARY KEY,
    serveur     VARCHAR(20) NOT NULL,
    message     TEXT,
    niveau      VARCHAR(10) DEFAULT 'INFO',
    cree_le     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO produits (nom, categorie, prix, stock) VALUES
    ('Laptop Pro 15"',   'Informatique',  1299.99,  42),
    ('Souris ergonomique','Périphériques',  49.90, 120),
    ('Clavier mécanique','Périphériques',  89.00,  75),
    ('Écran 27" 4K',     'Informatique',  599.00,  30),
    ('Hub USB-C 7 ports','Accessoires',    35.50, 200),
    ('Webcam HD 1080p',  'Périphériques',  79.99,  60),
    ('Casque audio',     'Accessoires',   129.00,  88),
    ('SSD 1To NVMe',     'Stockage',      109.00, 150);

INSERT INTO logs_app (serveur, message, niveau) VALUES
    ('web1', 'Démarrage du serveur web 1', 'INFO'),
    ('web2', 'Démarrage du serveur web 2', 'INFO'),
    ('db',   'Base de données initialisée avec succès', 'INFO');

CREATE USER readonly_web WITH PASSWORD 'readonlypass456';
GRANT CONNECT ON DATABASE appdb TO readonly_web;
GRANT USAGE ON SCHEMA public TO readonly_web;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO readonly_web;

SELECT 'Initialisation terminée : ' || COUNT(*) || ' produits insérés' AS status
FROM produits;