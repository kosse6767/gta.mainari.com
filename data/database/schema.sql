-- GTA II ONLINE Database Schema (MySQL 8)

CREATE TABLE IF NOT EXISTS gangs (
    id INT PRIMARY KEY AUTO_INCREMENT,
    name VARCHAR(100) NOT NULL UNIQUE,
    color VARCHAR(7) NOT NULL DEFAULT '#FF0000',
    territory VARCHAR(200)
);

CREATE TABLE IF NOT EXISTS players (
    id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(100) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    money DECIMAL(12, 2) NOT NULL DEFAULT 0.00 CHECK (money >= 0),
    reputation INT NOT NULL DEFAULT 0,
    health INT NOT NULL DEFAULT 100 CHECK (health BETWEEN 0 AND 100),
    gang_id INT DEFAULT NULL,
    is_gang_leader BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (gang_id) REFERENCES gangs(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS player_inventory (
    id INT PRIMARY KEY AUTO_INCREMENT,
    player_id INT NOT NULL,
    item_name VARCHAR(100) NOT NULL,
    quantity INT NOT NULL CHECK (quantity >= 0),
    UNIQUE (player_id, item_name),
    FOREIGN KEY (player_id) REFERENCES players(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS player_vehicles (
    id INT PRIMARY KEY AUTO_INCREMENT,
    player_id INT NOT NULL,
    vehicle_type VARCHAR(50) NOT NULL,
    vehicle_model VARCHAR(100) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'owned',
    FOREIGN KEY (player_id) REFERENCES players(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS player_properties (
    id INT PRIMARY KEY AUTO_INCREMENT,
    player_id INT NOT NULL,
    property_name VARCHAR(100) NOT NULL,
    UNIQUE (player_id, property_name),
    FOREIGN KEY (player_id) REFERENCES players(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS missions (
    id INT PRIMARY KEY AUTO_INCREMENT,
    mission_id VARCHAR(100) NOT NULL UNIQUE,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS player_missions (
    player_id INT NOT NULL,
    mission_id INT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    PRIMARY KEY (player_id, mission_id),
    FOREIGN KEY (player_id) REFERENCES players(id) ON DELETE CASCADE,
    FOREIGN KEY (mission_id) REFERENCES missions(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS locations (
    id INT PRIMARY KEY AUTO_INCREMENT,
    location_name VARCHAR(100) NOT NULL UNIQUE,
    district VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS weather (
    id INT PRIMARY KEY AUTO_INCREMENT,
    recorded_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    type ENUM('clear', 'cloudy', 'rain', 'fog') NOT NULL DEFAULT 'clear'
);

CREATE TABLE IF NOT EXISTS transactions (
    id INT PRIMARY KEY AUTO_INCREMENT,
    player_id INT NOT NULL,
    amount DECIMAL(12, 2) NOT NULL,
    reason VARCHAR(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (player_id) REFERENCES players(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS sessions (
    id INT PRIMARY KEY AUTO_INCREMENT,
    player_id INT NOT NULL,
    session_key CHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    end_at TIMESTAMP NULL,
    FOREIGN KEY (player_id) REFERENCES players(id) ON DELETE CASCADE
);
