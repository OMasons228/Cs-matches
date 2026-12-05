CREATE SCHEMA IF NOT EXISTS cs_matches;
SET search_path TO cs_matches, public;

-- 1. Таблица команд
CREATE TABLE team (
    team_id BIGSERIAL PRIMARY KEY,
    name VARCHAR(128) NOT NULL UNIQUE,
    tag VARCHAR(16) NOT NULL,
    region VARCHAR(32) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 2. Таблица игроков
CREATE TABLE player (
    player_id BIGSERIAL PRIMARY KEY,
    nickname VARCHAR(64) NOT NULL UNIQUE,
    first_name VARCHAR(64),
    last_name VARCHAR(64),
    country VARCHAR(3),
    current_team_id BIGINT REFERENCES team(team_id) ON DELETE SET NULL
);

-- 3. Таблица расширенных профилей игроков
CREATE TABLE player_profile (
    profile_id BIGSERIAL PRIMARY KEY,
    player_id BIGINT NOT NULL UNIQUE REFERENCES player(player_id) ON DELETE CASCADE,
    crosshair_code VARCHAR(128),
    sensitivity NUMERIC(4, 2) CHECK (sensitivity > 0),
    resolution VARCHAR(32),
    mouse_dpi INT CHECK (mouse_dpi > 0),
    social_links TEXT,
    bio TEXT
);

-- 4. Историческая таблица членства в командах
CREATE TABLE team_membership (
    membership_id BIGSERIAL PRIMARY KEY,
    player_id BIGINT NOT NULL REFERENCES player(player_id) ON DELETE CASCADE,
    team_id BIGINT NOT NULL REFERENCES team(team_id) ON DELETE CASCADE,
    joined_at DATE NOT NULL,
    left_at DATE,
    role VARCHAR(32) NOT NULL DEFAULT 'Rifler',
    CHECK (left_at IS NULL OR left_at >= joined_at)
);

-- 5. Таблица турниров
CREATE TABLE tournament (
    tournament_id BIGSERIAL PRIMARY KEY,
    name VARCHAR(128) NOT NULL,
    prize_pool NUMERIC(12, 2) CHECK (prize_pool >= 0),
    start_date DATE NOT NULL,
    end_date DATE,
    status VARCHAR(32) NOT NULL DEFAULT 'Upcoming' CHECK (status IN ('Upcoming', 'Ongoing', 'Completed', 'Cancelled')),
    CHECK (end_date IS NULL OR end_date >= start_date)
);

-- 6. Таблица матчей
CREATE TABLE match (
    match_id BIGSERIAL PRIMARY KEY,
    tournament_id BIGINT NOT NULL REFERENCES tournament(tournament_id) ON DELETE RESTRICT,
    team1_id BIGINT NOT NULL REFERENCES team(team_id) ON DELETE RESTRICT,
    team2_id BIGINT NOT NULL REFERENCES team(team_id) ON DELETE RESTRICT,
    winner_team_id BIGINT REFERENCES team(team_id) ON DELETE SET NULL,
    match_date TIMESTAMP WITH TIME ZONE NOT NULL,
    stage VARCHAR(64) NOT NULL,
    format VARCHAR(8) NOT NULL CHECK (format IN ('BO1', 'BO3', 'BO5')),
    CHECK (team1_id <> team2_id),
    CHECK (winner_team_id IS NULL OR winner_team_id IN (team1_id, team2_id))
);

-- 7. Таблица карт маппула
CREATE TABLE map (
    map_id BIGSERIAL PRIMARY KEY,
    name VARCHAR(64) NOT NULL UNIQUE,
    is_active_pool BOOLEAN NOT NULL DEFAULT TRUE
);

-- 8. Таблица стадии вето
CREATE TABLE map_veto (
    veto_id BIGSERIAL PRIMARY KEY,
    match_id BIGINT NOT NULL REFERENCES match(match_id) ON DELETE CASCADE,
    team_id BIGINT NOT NULL REFERENCES team(team_id) ON DELETE CASCADE,
    map_id BIGINT NOT NULL REFERENCES map(map_id) ON DELETE RESTRICT,
    action VARCHAR(8) NOT NULL CHECK (action IN ('pick', 'ban')),
    order_number INT NOT NULL CHECK (order_number > 0)
);

-- 9. Таблица сыгранных карт в матче
CREATE TABLE match_map (
    match_map_id BIGSERIAL PRIMARY KEY,
    match_id BIGINT NOT NULL REFERENCES match(match_id) ON DELETE CASCADE,
    map_id BIGINT NOT NULL REFERENCES map(map_id) ON DELETE RESTRICT,
    map_number INT NOT NULL CHECK (map_number BETWEEN 1 AND 5),
    team1_score INT NOT NULL DEFAULT 0 CHECK (team1_score >= 0),
    team2_score INT NOT NULL DEFAULT 0 CHECK (team2_score >= 0),
    winner_team_id BIGINT REFERENCES team(team_id) ON DELETE SET NULL
);

-- 10. Таблица статистики игроков на карте
CREATE TABLE player_map_stats (
    stat_id BIGSERIAL PRIMARY KEY,
    match_map_id BIGINT NOT NULL REFERENCES match_map(match_map_id) ON DELETE CASCADE,
    player_id BIGINT NOT NULL REFERENCES player(player_id) ON DELETE CASCADE,
    kills INT NOT NULL DEFAULT 0 CHECK (kills >= 0),
    deaths INT NOT NULL DEFAULT 0 CHECK (deaths >= 0),
    assists INT NOT NULL DEFAULT 0 CHECK (assists >= 0),
    rating NUMERIC(4, 2) NOT NULL DEFAULT 0.00 CHECK (rating >= 0.00),
    adr NUMERIC(5, 2) NOT NULL DEFAULT 0.00 CHECK (adr >= 0.00)
);

-- 11. Справочник оружия
CREATE TABLE weapon (
    weapon_id BIGSERIAL PRIMARY KEY,
    name VARCHAR(64) NOT NULL UNIQUE,
    type VARCHAR(32) NOT NULL CHECK (type IN ('Pistol', 'Rifle', 'Sniper Rifle', 'SMG', 'Heavy', 'Grenade', 'Equipment')),
    cost INT NOT NULL DEFAULT 0 CHECK (cost >= 0)
);

-- 12. Таблица статистики оружия у игроков на карте
CREATE TABLE player_weapon_stats (
    weapon_stat_id BIGSERIAL PRIMARY KEY,
    match_map_id BIGINT NOT NULL REFERENCES match_map(match_map_id) ON DELETE CASCADE,
    player_id BIGINT NOT NULL REFERENCES player(player_id) ON DELETE CASCADE,
    weapon_id BIGINT NOT NULL REFERENCES weapon(weapon_id) ON DELETE RESTRICT,
    kills INT NOT NULL DEFAULT 0 CHECK (kills >= 0),
    damage_dealt INT NOT NULL DEFAULT 0 CHECK (damage_dealt >= 0),
    headshots INT NOT NULL DEFAULT 0 CHECK (headshots >= 0 AND headshots <= kills),
    accuracy NUMERIC(5, 2) NOT NULL DEFAULT 0.00 CHECK (accuracy BETWEEN 0.00 AND 100.00)
);

-- Индексы для внешних ключей
CREATE INDEX idx_player_current_team ON player(current_team_id);
CREATE INDEX idx_team_membership_player ON team_membership(player_id);
CREATE INDEX idx_team_membership_team ON team_membership(team_id);
CREATE INDEX idx_match_tournament ON match(tournament_id);
CREATE INDEX idx_match_teams ON match(team1_id, team2_id);
CREATE INDEX idx_map_veto_match ON map_veto(match_id);
CREATE INDEX idx_match_map_match ON match_map(match_id);
CREATE INDEX idx_player_map_stats_map ON player_map_stats(match_map_id);
CREATE INDEX idx_player_map_stats_player ON player_map_stats(player_id);
CREATE INDEX idx_player_weapon_stats_map ON player_weapon_stats(match_map_id);
CREATE INDEX idx_player_weapon_stats_player ON player_weapon_stats(player_id);



SET search_path TO cs_matches, public;



COPY team(team_id, name, tag, region, created_at)
FROM '/var/csv_data/team.csv' WITH (FORMAT csv, HEADER true);

COPY map(map_id, name, is_active_pool)
FROM '/var/csv_data/map.csv' WITH (FORMAT csv, HEADER true);

COPY weapon(weapon_id, name, type, cost)
FROM '/var/csv_data/weapon.csv' WITH (FORMAT csv, HEADER true);

COPY tournament(tournament_id, name, prize_pool, start_date, end_date, status)
FROM '/var/csv_data/tournament.csv' WITH (FORMAT csv, HEADER true);




COPY player(player_id, nickname, first_name, last_name, country, current_team_id)
FROM '/var/csv_data/player.csv' WITH (FORMAT csv, HEADER true);

COPY player_profile(profile_id, player_id, crosshair_code, sensitivity, resolution, mouse_dpi, social_links, bio)
FROM '/var/csv_data/player_profile.csv' WITH (FORMAT csv, HEADER true);

COPY team_membership(membership_id, player_id, team_id, joined_at, left_at, role)
FROM '/var/csv_data/team_membership.csv' WITH (FORMAT csv, HEADER true);

COPY match(match_id, tournament_id, team1_id, team2_id, winner_team_id, match_date, stage, format)
FROM '/var/csv_data/match.csv' WITH (FORMAT csv, HEADER true);




COPY map_veto(veto_id, match_id, team_id, map_id, action, order_number)
FROM '/var/csv_data/map_veto.csv' WITH (FORMAT csv, HEADER true);

COPY match_map(match_map_id, match_id, map_id, map_number, team1_score, team2_score, winner_team_id)
FROM '/var/csv_data/match_map.csv' WITH (FORMAT csv, HEADER true);

COPY player_map_stats(stat_id, match_map_id, player_id, kills, deaths, assists, rating, adr)
FROM '/var/csv_data/player_map_stats.csv' WITH (FORMAT csv, HEADER true);

COPY player_weapon_stats(weapon_stat_id, match_map_id, player_id, weapon_id, kills, damage_dealt, headshots, accuracy)
FROM '/var/csv_data/player_weapon_stats.csv' WITH (FORMAT csv, HEADER true);
