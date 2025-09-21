select * from player_seasons; -- if we join this table to downstream table, we will have the spark shuffle that runs the compressions
-- we can to create a new table with array of details to help with that

-- look for things not changing eg. player name, height, college, country, draft number etc.
-- then we have the season and the different attributes of the season.

                              --struct that'sits own data type
CREATE TYPE seasons_stats AS (
                    season INTEGER,
                    gp INTEGER,
                    pts REAL,
                    reb REAL,
                    ast REAL
                             )
;

CREATE TYPE scoring_class AS ENUM ('star','good','average','bad');

-- values that don't change
CREATE TABLE players(
    player_name TEXT,
    height TEXT,
    college TEXT,
    country TEXT,
    draft_year TEXT,
    draft_round TEXT,
    draft_number TEXT,
    season_stats seasons_stats[],
    scoring_class scoring_class,
    years_since_last_season INTEGER,
    current_season INTEGER,
    PRIMARY KEY (player_name, current_season)
);

-- DROP TABLE players;

SELECT MIN(season) FROM player_seasons;

-- seed query for cumulation (thats why the full outer jin only takes one day.)
INSERT INTO players
WITH yesterday AS (
    SELECT * FROM players where current_season=2000
),
    today AS(
    SELECT * FROM player_seasons where season=2001
    )

select
COALESCE(t.player_name, y.player_name) AS player_name,
COALESCE(t.height, y.height) AS height,
COALESCE(t.college, y.college) AS college,
COALESCE(t.country, y.country) AS country,
COALESCE(t.draft_year, y.draft_year) AS draft_year,
COALESCE(t.draft_round, y.draft_round) AS draft_round,
COALESCE(t.draft_number, y.draft_number) AS draft_number,
CASE WHEN y.season_stats IS NULL
    THEN ARRAY[ROW (
        t.season,
        t.gp,
        t.pts,
        t.reb,
        t.ast) :: seasons_stats] -- :: casts the data to that type
WHEN t.season IS NOT NULL THEN y.season_stats || ARRAY [ROW ( -- || does concat
        t.season,
        t.gp,
        t.pts,
        t.reb,
        t.ast) :: seasons_stats]
    ELSE y.season_stats
END AS season_stats,
CASE
    WHEN t.season IS NOT NULL THEN
    CASE WHEN t.pts>20 THEN 'star'
         WHEN t.pts>15 THEN 'good'
        WHEN t.pts>10 THEN 'average'
       ELSE 'bad'
        END::scoring_class
    ELSE y.scoring_class
END as scoring_class,
CASE WHEN t.season IS NOT NULL THEN 0
ELSE y.years_since_last_season + 1
END as years_since_last_season,
COALESCE(t.season, y.current_season+1) as current_season
from today t FULL OUTER JOIN yesterday y
ON t.player_name=y.player_name;

with unnested AS (select player_name,
                         UNNEST(season_stats)::seasons_stats AS season_stats -- always do the join before unnesting to keep the data together
                  from players
                  where current_season = 2001
                    and player_name = 'Michael Jordan')

Select player_name, (season_stats::seasons_stats).*
FROM unnested

select
    player_name,
       (season_stats[CARDINALITY(season_stats)]::seasons_stats).pts /
       CASE WHEN(season_stats[1]::seasons_stats).pts=0 THEN 1 ELSE (season_stats[1]::seasons_stats).pts END as latest_season
from players where current_season=2001 AND scoring_class='star'
ORDER BY 2 DESC
-- AND player_name='Michael Jordan';

-- if there's no group by and everything can be done in the map step and there's no reduce step, this can be parallelizable