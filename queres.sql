SELECT 
    p.player_id,
    p.nickname,
    t.name AS team_name,
    COUNT(pms.match_map_id) AS total_maps_played,
    ROUND(AVG(pms.rating), 2) AS avg_rating,
    ROUND(AVG(pms.adr), 1) AS avg_adr
FROM player p
JOIN player_map_stats pms ON p.player_id = pms.player_id
LEFT JOIN team t ON p.current_team_id = t.team_id
GROUP BY p.player_id, p.nickname, t.name
HAVING COUNT(pms.match_map_id) >= 5
ORDER BY avg_rating DESC
LIMIT 10;

SELECT 
    m.match_id,
    tr.name AS tournament_name,
    m.stage,
    m.format,
    t1.name AS team1_name,
    t2.name AS team2_name,
    tw.name AS winner_name,
    m.match_date
FROM match m
JOIN tournament tr ON m.tournament_id = tr.tournament_id
JOIN team t1 ON m.team1_id = t1.team_id
JOIN team t2 ON m.team2_id = t2.team_id
LEFT JOIN team tw ON m.winner_team_id = tw.team_id
ORDER BY m.match_date DESC;

SELECT 
    p.player_id,
    p.nickname,
    p.first_name,
    p.last_name,
    p.country
FROM player p
WHERE p.current_team_id IS NULL
  AND NOT EXISTS (
      SELECT 1 
      FROM player_map_stats pms 
      WHERE pms.player_id = p.player_id
  );


SELECT DISTINCT
    mm.match_map_id,
    m.match_id,
    mp.name AS map_name,
    mm.team1_score,
    mm.team2_score,
    (mm.team1_score + mm.team2_score) AS total_rounds
FROM match_map mm
JOIN match m ON mm.match_id = m.match_id
JOIN map mp ON mm.map_id = mp.map_id
JOIN player_map_stats pms ON mm.match_map_id = pms.match_map_id
WHERE (mm.team1_score + mm.team2_score) > 24
  AND pms.rating > (
      SELECT AVG(rating) 
      FROM player_map_stats
  );


WITH TeamMapPerformance AS (
    SELECT 
        t.team_id,
        t.name AS team_name,
        mp.name AS map_name,
        COUNT(mm.match_map_id) AS total_played,
        SUM(CASE WHEN mm.winner_team_id = t.team_id THEN 1 ELSE 0 END) AS total_wins
    FROM team t
    JOIN match m ON t.team_id IN (m.team1_id, m.team2_id)
    JOIN match_map mm ON m.match_id = mm.match_id
    JOIN map mp ON mm.map_id = mp.map_id
    GROUP BY t.team_id, t.name, mp.name
)
SELECT 
    team_name,
    map_name,
    total_played,
    total_wins,
    ROUND((total_wins::NUMERIC / total_played) * 100, 2) AS win_rate_pct
FROM TeamMapPerformance
WHERE total_played >= 3
ORDER BY win_rate_pct DESC;


WITH PlayerAvgADR AS (
    SELECT 
        p.player_id,
        p.nickname,
        p.current_team_id,
        ROUND(AVG(pms.adr), 1) AS avg_adr
    FROM player p
    JOIN player_map_stats pms ON p.player_id = pms.player_id
    WHERE p.current_team_id IS NOT NULL
    GROUP BY p.player_id, p.nickname, p.current_team_id
)
SELECT 
    t.name AS team_name,
    pa.nickname,
    pa.avg_adr,
    DENSE_RANK() OVER (PARTITION BY pa.current_team_id ORDER BY pa.avg_adr DESC) AS rank_in_team
FROM PlayerAvgADR pa
JOIN team t ON pa.current_team_id = t.team_id
ORDER BY t.name, rank_in_team;


SELECT 
    p.nickname,
    m.match_date,
    mp.name AS map_name,
    pms.rating AS map_rating,
    ROUND(AVG(pms.rating) OVER (
        PARTITION BY p.player_id 
        ORDER BY m.match_date 
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ), 2) AS cumulative_avg_rating
FROM player_map_stats pms
JOIN player p ON pms.player_id = p.player_id
JOIN match_map mm ON pms.match_map_id = mm.match_map_id
JOIN match m ON mm.match_id = m.match_id
JOIN map mp ON mm.map_id = mp.map_id
ORDER BY p.nickname, m.match_date;


SELECT 
    p.nickname,
    mp.name AS current_map,
    pms.rating AS current_rating,
    LAG(pms.rating, 1) OVER (PARTITION BY p.player_id ORDER BY m.match_date) AS previous_map_rating,
    ROUND(pms.rating - LAG(pms.rating, 1) OVER (PARTITION BY p.player_id ORDER BY m.match_date), 2) AS rating_diff
FROM player_map_stats pms
JOIN player p ON pms.player_id = p.player_id
JOIN match_map mm ON pms.match_map_id = mm.match_map_id
JOIN match m ON mm.match_id = m.match_id
JOIN map mp ON mm.map_id = mp.map_id
ORDER BY p.nickname, m.match_date;


SELECT 
    w.name AS weapon_name,
    w.type AS weapon_type,
    SUM(pws.kills) AS total_kills,
    SUM(pws.headshots) AS total_headshots,
    ROUND((SUM(pws.headshots)::NUMERIC / NULLIF(SUM(pws.kills), 0)) * 100, 2) AS global_headshot_pct
FROM player_weapon_stats pws
JOIN weapon w ON pws.weapon_id = w.weapon_id
GROUP BY w.weapon_id, w.name, w.type
HAVING SUM(pws.kills) >= 50
ORDER BY global_headshot_pct DESC;


SELECT 
    p.nickname,
    mp.name AS map_name,
    pms.rating AS map_rating,
    m.match_date
FROM player_map_stats pms
JOIN player p ON pms.player_id = p.player_id
JOIN match_map mm ON pms.match_map_id = mm.match_map_id
JOIN match m ON mm.match_id = m.match_id
JOIN map mp ON mm.map_id = mp.map_id
WHERE pms.rating > (
    SELECT AVG(pms2.rating) + 0.35
    FROM player_map_stats pms2
    WHERE pms2.player_id = pms.player_id
)
ORDER BY pms.rating DESC;


WITH FinalMapPicks AS (
    SELECT 
        mp.name AS map_name,
        COUNT(mm.match_map_id) AS times_played,
        SUM(mm.team1_score + mm.team2_score) AS total_rounds_played
    FROM match_map mm
    JOIN match m ON mm.match_id = m.match_id
    JOIN map mp ON mm.map_id = mp.map_id
    WHERE m.stage = 'Final'
    GROUP BY mp.map_id, mp.name
)
SELECT 
    map_name,
    times_played,
    total_rounds_played,
    ROW_NUMBER() OVER (ORDER BY times_played DESC, total_rounds_played DESC) AS popularity_rank
FROM FinalMapPicks;


SELECT 
    t.name AS team_name,
    SUM(tr.prize_pool) AS estimated_prizes,
    ROUND((SUM(tr.prize_pool) / (SELECT SUM(prize_pool) FROM tournament WHERE status = 'Completed')) * 100, 2) AS prize_share_pct
FROM team t
JOIN match m ON t.team_id = m.winner_team_id
JOIN tournament tr ON m.tournament_id = tr.tournament_id
WHERE m.stage = 'Final' AND tr.status = 'Completed'
GROUP BY t.team_id, t.name
ORDER BY estimated_prizes DESC;


WITH PlayerRatings AS (
    SELECT 
        p.player_id,
        p.nickname,
        ROUND(AVG(pms.rating), 2) AS avg_rating
    FROM player p
    JOIN player_map_stats pms ON p.player_id = pms.player_id
    GROUP BY p.player_id, p.nickname
)
SELECT 
    nickname,
    avg_rating,
    NTILE(4) OVER (ORDER BY avg_rating DESC) AS performance_quartile
FROM PlayerRatings
ORDER BY avg_rating DESC;


SELECT 
    t.name AS team_name,
    COUNT(mv.veto_id) AS total_own_picks,
    SUM(CASE WHEN mm.winner_team_id = t.team_id THEN 1 ELSE 0 END) AS wins_on_own_pick,
    ROUND((SUM(CASE WHEN mm.winner_team_id = t.team_id THEN 1 ELSE 0 END)::NUMERIC / COUNT(mv.veto_id)) * 100, 2) AS own_pick_winrate_pct
FROM map_veto mv
JOIN team t ON mv.team_id = t.team_id
JOIN match_map mm ON mv.match_id = mm.match_id AND mv.map_id = mm.map_id
WHERE mv.action = 'pick'
GROUP BY t.team_id, t.name
HAVING COUNT(mv.veto_id) >= 2
ORDER BY own_pick_winrate_pct DESC;


WITH FirstMapStats AS (
    SELECT 
        tr.name AS tournament_name,
        p.nickname,
        pms.rating,
        FIRST_VALUE(p.nickname) OVER (
            PARTITION BY tr.tournament_id 
            ORDER BY pms.rating DESC
        ) AS top_player_nickname,
        FIRST_VALUE(pms.rating) OVER (
            PARTITION BY tr.tournament_id 
            ORDER BY pms.rating DESC
        ) AS top_player_rating
    FROM tournament tr
    JOIN match m ON tr.tournament_id = m.tournament_id
    JOIN match_map mm ON m.match_id = mm.match_id AND mm.map_number = 1
    JOIN player_map_stats pms ON mm.match_map_id = pms.match_map_id
    JOIN player p ON pms.player_id = p.player_id
)
SELECT DISTINCT 
    tournament_name,
    top_player_nickname,
    top_player_rating
FROM FirstMapStats
ORDER BY tournament_name;


WITH TournamentPlayerStats AS (
    SELECT 
        tr.tournament_id,
        tr.name AS tournament_name,
        p.player_id,
        p.nickname,
        COUNT(DISTINCT mm.match_map_id) AS maps_played,
        SUM(pms.kills) AS total_kills,
        SUM(pms.deaths) AS total_deaths,
        ROUND(AVG(pms.rating), 2) AS avg_rating,
        ROUND(AVG(pms.adr), 1) AS avg_adr,
        ROUND(SUM(pms.kills)::NUMERIC / NULLIF(SUM(pms.deaths), 0), 2) AS kd_ratio
    FROM tournament tr
    JOIN match m ON tr.tournament_id = m.tournament_id
    JOIN match_map mm ON m.match_id = mm.match_id
    JOIN player_map_stats pms ON mm.match_map_id = pms.match_map_id
    JOIN player p ON pms.player_id = p.player_id
    GROUP BY tr.tournament_id, tr.name, p.player_id, p.nickname
    HAVING COUNT(DISTINCT mm.match_map_id) >= 3
),
MvpScoring AS (
    SELECT 
        tournament_name,
        nickname,
        maps_played,
        avg_rating,
        avg_adr,
        kd_ratio,
        ROUND((avg_rating * 0.5 + (avg_adr / 100.0) * 0.3 + kd_ratio * 0.2), 3) AS mvp_score,
        DENSE_RANK() OVER (PARTITION BY tournament_id ORDER BY (avg_rating * 0.5 + (avg_adr / 100.0) * 0.3 + kd_ratio * 0.2) DESC) AS mvp_rank
    FROM TournamentPlayerStats
)
SELECT 
    tournament_name,
    nickname,
    maps_played,
    avg_rating,
    avg_adr,
    kd_ratio,
    mvp_score
FROM MvpScoring
WHERE mvp_rank = 1
ORDER BY tournament_name;
