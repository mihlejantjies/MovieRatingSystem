Create Database MovieRating; 

/* =====================================================================
   MOVIE RATING SYSTEM - SQL Server (T-SQL) practice script (INTERMEDIATE)
   Tables : Directors, Genres, Movies, MovieGenres (many-to-many),
            Viewers, Ratings, MovieStats (cached totals kept up to date by a trigger)

   Intermediate topics covered
     - weighted ("Bayesian") ratings so one 10/10 doesn't beat 50 ratings of 9
     - CTEs, window functions (ROW_NUMBER, RANK, running averages)
     - STRING_AGG, PIVOT, conditional aggregation, STDEV
     - self-joins: "viewers with similar taste"
     - recommendations: movies similar viewers loved that you haven't seen
     - relational division (viewers who rated ALL films by a director)
     - a trigger, an upsert stored procedure with a transaction

   Run the whole file top-to-bottom in SSMS or Azure Data Studio.
   Rating dates are generated relative to TODAY. Each query in sections
   4 and 5 declares its own variables, so you can run one at a time.
   (Film titles and directors are real; the viewers and their ratings are made up.)
   ===================================================================== */



-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------
CREATE TABLE Directors (
    DirectorID INT IDENTITY(1,1) PRIMARY KEY,
    Name       NVARCHAR(100) NOT NULL CONSTRAINT UQ_Directors_Name UNIQUE
);

CREATE TABLE Genres (
    GenreID INT IDENTITY(1,1) PRIMARY KEY,
    Name    NVARCHAR(40) NOT NULL CONSTRAINT UQ_Genres_Name UNIQUE
);

CREATE TABLE Movies (
    MovieID     INT IDENTITY(1,1) PRIMARY KEY,
    Title       NVARCHAR(150) NOT NULL,
    ReleaseYear SMALLINT      NOT NULL,
    RuntimeMin  SMALLINT      NULL,
    DirectorID  INT           NOT NULL CONSTRAINT FK_Movies_Directors REFERENCES Directors(DirectorID),
    CONSTRAINT UQ_Movies_TitleYear UNIQUE (Title, ReleaseYear),
    CONSTRAINT CK_Movies_Year CHECK (ReleaseYear BETWEEN 1888 AND 2100)
);

-- Link table: a movie has many genres, a genre has many movies
CREATE TABLE MovieGenres (
    MovieID INT NOT NULL CONSTRAINT FK_MG_Movies REFERENCES Movies(MovieID),
    GenreID INT NOT NULL CONSTRAINT FK_MG_Genres REFERENCES Genres(GenreID),
    CONSTRAINT PK_MovieGenres PRIMARY KEY (MovieID, GenreID)
);

CREATE TABLE Viewers (
    ViewerID INT IDENTITY(1,1) PRIMARY KEY,
    Username NVARCHAR(40)  NOT NULL CONSTRAINT UQ_Viewers_Username UNIQUE,
    Email    NVARCHAR(120) NOT NULL CONSTRAINT UQ_Viewers_Email UNIQUE,
    Country  NVARCHAR(40)  NULL,
    JoinDate DATE          NOT NULL CONSTRAINT DF_Viewers_Join DEFAULT CAST(GETDATE() AS DATE)
);

CREATE TABLE Ratings (
    RatingID INT IDENTITY(1,1) PRIMARY KEY,
    ViewerID INT      NOT NULL CONSTRAINT FK_Ratings_Viewers REFERENCES Viewers(ViewerID),
    MovieID  INT      NOT NULL CONSTRAINT FK_Ratings_Movies  REFERENCES Movies(MovieID),
    Score    TINYINT  NOT NULL,                       -- 1 to 10
    Review   NVARCHAR(500) NULL,
    RatedAt  DATE     NOT NULL CONSTRAINT DF_Ratings_At DEFAULT CAST(GETDATE() AS DATE),
    CONSTRAINT CK_Ratings_Score CHECK (Score BETWEEN 1 AND 10),
    CONSTRAINT UQ_Ratings_OnePerViewer UNIQUE (ViewerID, MovieID)    -- one rating per viewer per movie
);

CREATE INDEX IX_Ratings_Movie  ON Ratings (MovieID) INCLUDE (Score);
CREATE INDEX IX_Movies_Director ON Movies (DirectorID);

-- Cached totals so "top movies" pages don't re-scan every rating. Kept in sync by a trigger.
CREATE TABLE MovieStats (
    MovieID     INT PRIMARY KEY CONSTRAINT FK_Stats_Movies REFERENCES Movies(MovieID),
    RatingCount INT          NOT NULL CONSTRAINT DF_Stats_Count DEFAULT 0,
    AvgScore    DECIMAL(4,2) NULL
);
GO

-- ---------------------------------------------------------------------
-- 2. Trigger: recalculate MovieStats whenever ratings change
--    "inserted" and "deleted" are special tables holding the new / old rows.
--    An UPDATE puts the old row in deleted and the new row in inserted.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_Ratings_RefreshStats
ON Ratings
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Affected TABLE (MovieID INT PRIMARY KEY);
    INSERT INTO @Affected (MovieID)
    SELECT MovieID FROM inserted
    UNION                                   -- UNION removes duplicates, so each movie appears once
    SELECT MovieID FROM deleted;

    DELETE FROM MovieStats WHERE MovieID IN (SELECT MovieID FROM @Affected);

    INSERT INTO MovieStats (MovieID, RatingCount, AvgScore)
    SELECT  a.MovieID,
            COUNT(r.RatingID),
            CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2))   -- NULL if no ratings left
    FROM    @Affected a
    LEFT JOIN Ratings r ON r.MovieID = a.MovieID
    GROUP BY a.MovieID;
END
GO

-- ---------------------------------------------------------------------
-- 3. Sample data
-- ---------------------------------------------------------------------
INSERT INTO Directors (Name) VALUES
 (N'Frank Darabont'), (N'Francis Ford Coppola'), (N'Christopher Nolan'), (N'Quentin Tarantino'),   -- 1-4
 (N'Bong Joon-ho'), (N'The Wachowskis'), (N'Hayao Miyazaki'), (N'Jordan Peele'),                   -- 5-8
 (N'George Miller'), (N'Damien Chazelle'), (N'Ryan Coogler'), (N'Tommy Wiseau'),                   -- 9-12
 (N'Denis Villeneuve');                                                                            -- 13

INSERT INTO Genres (Name) VALUES
 (N'Drama'), (N'Crime'), (N'Action'), (N'Sci-Fi'), (N'Thriller'),          -- 1-5
 (N'Horror'), (N'Animation'), (N'Fantasy'), (N'Comedy'), (N'Adventure');   -- 6-10

INSERT INTO Movies (Title, ReleaseYear, RuntimeMin, DirectorID) VALUES
 (N'The Shawshank Redemption', 1994, 142, 1),   -- 1
 (N'The Godfather',            1972, 175, 2),   -- 2
 (N'The Dark Knight',          2008, 152, 3),   -- 3
 (N'Inception',                2010, 148, 3),   -- 4
 (N'Pulp Fiction',             1994, 154, 4),   -- 5
 (N'Parasite',                 2019, 132, 5),   -- 6
 (N'Interstellar',             2014, 169, 3),   -- 7
 (N'The Matrix',               1999, 136, 6),   -- 8
 (N'Spirited Away',            2001, 125, 7),   -- 9   (only ONE rating - a 10)
 (N'Get Out',                  2017, 104, 8),   -- 10
 (N'Mad Max: Fury Road',       2015, 120, 9),   -- 11
 (N'Whiplash',                 2014, 106, 10),  -- 12  (two ratings: 10 and 9)
 (N'Black Panther',            2018, 134, 11),  -- 13
 (N'The Room',                 2003,  99, 12),  -- 14  (cult "so bad it's good")
 (N'Dune: Part Two',           2024, 166, 13);  -- 15  (nobody has rated it yet)

INSERT INTO MovieGenres (MovieID, GenreID) VALUES
 (1,1),
 (2,2),(2,1),
 (3,3),(3,2),(3,1),
 (4,4),(4,3),(4,5),
 (5,2),(5,1),
 (6,5),(6,1),(6,9),
 (7,4),(7,1),(7,10),
 (8,4),(8,3),
 (9,7),(9,8),(9,10),
 (10,6),(10,5),
 (11,3),(11,4),(11,10),
 (12,1),
 (13,3),(13,4),(13,10),
 (14,1),
 (15,4),(15,10);

INSERT INTO Viewers (Username, Email, Country, JoinDate) VALUES
 (N'thabo_n',   N'thabo@example.com',   N'South Africa', '2025-11-02'),  -- 1
 (N'lerato_m',  N'lerato@example.com',  N'South Africa', '2025-11-20'),  -- 2
 (N'aisha_p',   N'aisha@example.com',   N'South Africa', '2025-12-05'),  -- 3
 (N'sipho_d',   N'sipho@example.com',   N'Nigeria',      '2026-01-14'),  -- 4
 (N'emily_j',   N'emily@example.com',   N'UK',           '2026-01-30'),  -- 5
 (N'kagiso_m',  N'kagiso@example.com',  N'South Africa', '2026-02-11'),  -- 6
 (N'naledi_k',  N'naledi@example.com',  N'South Africa', '2026-03-03'),  -- 7
 (N'pieter_b',  N'pieter@example.com',  N'USA',          '2026-03-19'),  -- 8
 (N'zanele_m',  N'zanele@example.com',  N'South Africa', '2026-04-08'),  -- 9
 (N'ryan_n',    N'ryan@example.com',    N'South Africa', '2026-04-22'),  -- 10
 (N'chloe_a',   N'chloe@example.com',   N'UK',           '2026-05-16');  -- 11 (hasn't rated anything)

-- (ViewerID, MovieID, Score, DaysAgo, Review). The trigger fills MovieStats as these go in.
DECLARE @Today DATE = CAST(GETDATE() AS DATE);

INSERT INTO Ratings (ViewerID, MovieID, Score, RatedAt, Review)
SELECT v.ViewerID, v.MovieID, v.Score, DATEADD(DAY, -v.DaysAgo, @Today), v.Review
FROM (VALUES
    -- thabo
    (1,1,10,160,N'Perfect.'), (1,2, 9,150,NULL), (1,3, 9,140,NULL), (1,4, 8,120,NULL),
    (1,5, 7,100,NULL),        (1,7, 9, 30,N'Great score and visuals'),
    -- lerato
    (2,1, 9,155,NULL), (2,3, 8,135,NULL), (2,4, 9,118,NULL),
    (2,6,10, 60,N'Best film of the decade'), (2,7, 8, 28,NULL),
    -- aisha
    (3,1,10,170,NULL), (3,2,10,165,NULL), (3,3,10,130,NULL), (3,5, 9, 95,NULL),
    (3,6, 9, 58,NULL), (3,12,10,20,N'Edge of my seat'),
    -- sipho
    (4,3, 7,125,NULL), (4,4, 6,110,NULL), (4,8, 8, 90,NULL), (4,11, 9, 70,NULL),
    (4,13,7, 45,NULL), (4,10, 6, 40,NULL), (4,14, 5,  5,N'So bad it is good'),
    -- emily
    (5,6, 9, 57,NULL), (5,10, 9, 38,NULL), (5,9,10, 25,N'Magical'),
    (5,5, 8, 85,NULL), (5,14, 2,  4,N'Painful'),
    -- kagiso
    (6,3, 9,128,NULL), (6,4, 9,112,NULL), (6,7,10, 29,NULL),
    (6,8, 9, 88,NULL), (6,11, 8, 68,NULL), (6,13, 8, 44,NULL),
    -- naledi
    (7,1, 8,158,NULL), (7,2, 7,148,NULL), (7,14, 1,  3,N'Unwatchable'), (7,12, 9, 18,NULL),
    -- pieter
    (8,2, 9,152,NULL), (8,5,10, 98,NULL), (8,14, 3,  6,NULL), (8,3, 8,138,NULL),
    -- zanele
    (9,6, 8, 59,NULL), (9,10, 8, 39,NULL), (9,11, 7, 69,NULL), (9,13, 9, 43,NULL), (9,1, 7,156,NULL),
    -- ryan
    (10,3, 9,132,NULL), (10,4,10,114,NULL), (10,7, 9, 27,NULL),
    (10,8,10, 89,NULL), (10,11,10, 66,NULL), (10,13, 8, 42,NULL)
) AS v(ViewerID, MovieID, Score, DaysAgo, Review);

-- Movies with no ratings still deserve a (zero) stats row
INSERT INTO MovieStats (MovieID, RatingCount, AvgScore)
SELECT m.MovieID, 0, NULL
FROM   Movies m
WHERE  NOT EXISTS (SELECT 1 FROM MovieStats s WHERE s.MovieID = m.MovieID);
GO

-- ---------------------------------------------------------------------
-- 4. View: leaderboard using a WEIGHTED rating
--
--    WeightedScore = (v / (v + m)) * R  +  (m / (v + m)) * C
--       v = this movie's number of ratings      R = this movie's average
--       m = votes needed before we trust it (3)  C = average of ALL ratings
--
--    A movie with few votes gets pulled toward the global average C.
--    As votes grow, v/(v+m) approaches 1 and the movie's own average takes over.
--    (This is the idea behind IMDb's Top 250 formula.)
-- ---------------------------------------------------------------------
CREATE VIEW vw_MovieLeaderboard
AS
SELECT  m.MovieID,
        m.Title,
        m.ReleaseYear,
        st.RatingCount,
        st.AvgScore,
        CAST( (st.RatingCount * 1.0 / (st.RatingCount + 3)) * st.AvgScore
            + (3.0 / (st.RatingCount + 3)) * (SELECT AVG(CAST(Score AS DECIMAL(5,2))) FROM Ratings)
              AS DECIMAL(4,2)) AS WeightedScore
FROM    Movies m
JOIN    MovieStats st ON st.MovieID = m.MovieID
WHERE   st.RatingCount > 0;
GO

/* =====================================================================
   5. THE CORE QUESTIONS
   ===================================================================== */

-- Q1. Top movies: plain average vs weighted average side by side.
--     Spirited Away (one 10) and Whiplash (10 and 9) lead on the plain average
--     but drop down once we weight by how many people actually rated them.
SELECT TOP (10)
        Title,
        RatingCount,
        AvgScore,
        WeightedScore,
        RANK() OVER (ORDER BY AvgScore DESC)      AS PlainRank,
        RANK() OVER (ORDER BY WeightedScore DESC) AS WeightedRank
FROM    vw_MovieLeaderboard
ORDER BY WeightedScore DESC;

-- Q2. The same calculation written out in full with a CTE, so you can see every step
DECLARE @MinVotes INT = 3;

WITH Global AS (
    SELECT AVG(CAST(Score AS DECIMAL(5,2))) AS C FROM Ratings
),
PerMovie AS (
    SELECT  m.MovieID, m.Title,
            COUNT(r.RatingID)                    AS v,
            AVG(CAST(r.Score AS DECIMAL(5,2)))   AS R
    FROM    Movies m
    LEFT JOIN Ratings r ON r.MovieID = m.MovieID
    GROUP BY m.MovieID, m.Title
)
SELECT  p.Title, p.v AS Votes,
        CAST(p.R AS DECIMAL(4,2)) AS AvgScore,
        CAST(g.C AS DECIMAL(4,2)) AS GlobalAvg,
        CAST((p.v * 1.0 / (p.v + @MinVotes)) * p.R
           + (@MinVotes * 1.0 / (p.v + @MinVotes)) * g.C AS DECIMAL(4,2)) AS WeightedScore
FROM    PerMovie p
CROSS JOIN Global g
WHERE   p.v > 0
ORDER BY WeightedScore DESC;

-- Q3. Movie list with all genres on one line (STRING_AGG).
--     The genre lookup is a correlated subquery so it doesn't multiply the rating rows.
SELECT  m.Title,
        m.ReleaseYear,
        d.Name AS Director,
        (SELECT STRING_AGG(g.Name, N', ') WITHIN GROUP (ORDER BY g.Name)
         FROM   MovieGenres mg
         JOIN   Genres g ON g.GenreID = mg.GenreID
         WHERE  mg.MovieID = m.MovieID) AS Genres,
        st.RatingCount,
        st.AvgScore
FROM    Movies m
JOIN    Directors d  ON d.DirectorID = m.DirectorID
JOIN    MovieStats st ON st.MovieID  = m.MovieID
ORDER BY st.AvgScore DESC, m.Title;

-- Q4. Best movie in EACH genre (needs at least 2 ratings): ROW_NUMBER per partition
SELECT Genre, Title, AvgScore, RatingCount
FROM (
    SELECT  g.Name AS Genre, m.Title, st.AvgScore, st.RatingCount,
            ROW_NUMBER() OVER (PARTITION BY g.GenreID
                               ORDER BY st.AvgScore DESC, st.RatingCount DESC) AS rn
    FROM    Genres g
    JOIN    MovieGenres mg ON mg.GenreID = g.GenreID
    JOIN    Movies m       ON m.MovieID  = mg.MovieID
    JOIN    MovieStats st  ON st.MovieID = m.MovieID
    WHERE   st.RatingCount >= 2
) x
WHERE rn = 1
ORDER BY Genre;

-- Q5. Score histogram per movie with PIVOT: one column per score 1..10
SELECT *
FROM (
    SELECT m.Title, r.Score
    FROM   Ratings r
    JOIN   Movies m ON m.MovieID = r.MovieID
) src
PIVOT (COUNT(Score) FOR Score IN ([1],[2],[3],[4],[5],[6],[7],[8],[9],[10])) p
ORDER BY Title;

-- Q6. Low / Mid / High buckets with a little text bar chart (conditional aggregation)
SELECT  m.Title,
        SUM(CASE WHEN r.Score <= 4 THEN 1 ELSE 0 END)               AS Low_1to4,
        SUM(CASE WHEN r.Score BETWEEN 5 AND 7 THEN 1 ELSE 0 END)    AS Mid_5to7,
        SUM(CASE WHEN r.Score >= 8 THEN 1 ELSE 0 END)               AS High_8to10,
        REPLICATE(N'#', COUNT(r.RatingID))                          AS Bar
FROM    Movies m
LEFT JOIN Ratings r ON r.MovieID = m.MovieID
GROUP BY m.MovieID, m.Title
ORDER BY COUNT(r.RatingID) DESC, m.Title;
GO

/* =====================================================================
   6. MORE INTERMEDIATE QUERIES
   ===================================================================== */

-- Polarizing movies: high standard deviation = people disagree (min 4 ratings)
SELECT  m.Title,
        COUNT(*)                                  AS Ratings,
        CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS AvgScore,
        CAST(STDEV(CAST(r.Score AS FLOAT)) AS DECIMAL(4,2))      AS Spread,
        MIN(r.Score) AS Lowest, MAX(r.Score) AS Highest
FROM    Ratings r
JOIN    Movies m ON m.MovieID = r.MovieID
GROUP BY m.MovieID, m.Title
HAVING  COUNT(*) >= 4
ORDER BY Spread DESC;

-- Harsh vs generous raters: each viewer's average against everyone's average
WITH Overall AS (
    SELECT AVG(CAST(Score AS DECIMAL(5,2))) AS OverallAvg FROM Ratings
)
SELECT  v.Username,
        COUNT(*)                                                   AS Ratings,
        CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2))   AS TheirAvg,
        CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) - o.OverallAvg AS DECIMAL(4,2)) AS VsEveryone
FROM    Ratings r
JOIN    Viewers v ON v.ViewerID = r.ViewerID
CROSS JOIN Overall o
GROUP BY v.ViewerID, v.Username, o.OverallAvg
HAVING  COUNT(*) >= 4
ORDER BY VsEveryone;

-- Each rating compared with that movie's average (window function, no GROUP BY needed)
SELECT  v.Username,
        m.Title,
        r.Score,
        CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) OVER (PARTITION BY r.MovieID) AS DECIMAL(4,2)) AS MovieAvg,
        CAST(r.Score - AVG(CAST(r.Score AS DECIMAL(5,2))) OVER (PARTITION BY r.MovieID) AS DECIMAL(4,2)) AS DiffFromAvg
FROM    Ratings r
JOIN    Viewers v ON v.ViewerID = r.ViewerID
JOIN    Movies  m ON m.MovieID  = r.MovieID
ORDER BY ABS(r.Score - AVG(CAST(r.Score AS DECIMAL(5,2))) OVER (PARTITION BY r.MovieID)) DESC;

-- Monthly activity with a RUNNING (cumulative) average
WITH Monthly AS (
    SELECT  DATEFROMPARTS(YEAR(RatedAt), MONTH(RatedAt), 1) AS MonthStart,
            COUNT(*)                   AS RatingCount,
            SUM(CAST(Score AS INT))    AS ScoreSum
    FROM    Ratings
    GROUP BY DATEFROMPARTS(YEAR(RatedAt), MONTH(RatedAt), 1)
)
SELECT  MonthStart,
        RatingCount,
        CAST(1.0 * ScoreSum / RatingCount AS DECIMAL(4,2)) AS AvgThisMonth,
        CAST(1.0 * SUM(ScoreSum)    OVER (ORDER BY MonthStart ROWS UNBOUNDED PRECEDING)
                 / SUM(RatingCount) OVER (ORDER BY MonthStart ROWS UNBOUNDED PRECEDING)
             AS DECIMAL(4,2)) AS RunningAvg
FROM    Monthly
ORDER BY MonthStart;

-- Average by decade of release
SELECT  (m.ReleaseYear / 10) * 10                       AS Decade,      -- integer division trims the last digit
        COUNT(DISTINCT m.MovieID)                       AS Movies,
        COUNT(r.RatingID)                               AS Ratings,
        CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS AvgScore
FROM    Movies m
LEFT JOIN Ratings r ON r.MovieID = m.MovieID
GROUP BY (m.ReleaseYear / 10) * 10
ORDER BY Decade;

-- Directors: average across all their rated films (min 2 rated films)
SELECT  d.Name AS Director,
        COUNT(DISTINCT m.MovieID) AS RatedFilms,
        COUNT(r.RatingID)         AS Ratings,
        CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS AvgScore
FROM    Directors d
JOIN    Movies  m ON m.DirectorID = d.DirectorID
JOIN    Ratings r ON r.MovieID    = m.MovieID
GROUP BY d.DirectorID, d.Name
HAVING  COUNT(DISTINCT m.MovieID) >= 2
ORDER BY AvgScore DESC;

-- Viewers with SIMILAR TASTE: self-join on Ratings.
-- a.ViewerID < b.ViewerID so each pair appears once and nobody is paired with themselves.
SELECT  va.Username AS ViewerA,
        vb.Username AS ViewerB,
        COUNT(*)    AS SharedMovies,
        CAST(AVG(ABS(CAST(a.Score AS DECIMAL(5,2)) - b.Score)) AS DECIMAL(4,2)) AS AvgGap   -- lower = more alike
FROM    Ratings a
JOIN    Ratings b  ON b.MovieID = a.MovieID AND a.ViewerID < b.ViewerID
JOIN    Viewers va ON va.ViewerID = a.ViewerID
JOIN    Viewers vb ON vb.ViewerID = b.ViewerID
GROUP BY va.Username, vb.Username
HAVING  COUNT(*) >= 3
ORDER BY AvgGap, SharedMovies DESC;

-- Viewers who haven't rated anything, and movies nobody has rated
SELECT v.Username FROM Viewers v
WHERE  NOT EXISTS (SELECT 1 FROM Ratings r WHERE r.ViewerID = v.ViewerID);

SELECT m.Title FROM Movies m
WHERE  NOT EXISTS (SELECT 1 FROM Ratings r WHERE r.MovieID = m.MovieID);

-- Check the trigger's cache matches the real numbers (should return no rows)
SELECT  st.MovieID, st.RatingCount, st.AvgScore
FROM    MovieStats st
OUTER APPLY (SELECT COUNT(*) AS c, CAST(AVG(CAST(Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS a
             FROM Ratings r WHERE r.MovieID = st.MovieID) actual
WHERE   st.RatingCount <> actual.c OR ISNULL(st.AvgScore, -1) <> ISNULL(actual.a, -1);
GO

/* =====================================================================
   7. STORED PROCEDURES
   ===================================================================== */

-- Rate a movie (or change an existing rating): an "upsert" inside a transaction
CREATE OR ALTER PROCEDURE usp_RateMovie
    @ViewerID INT,
    @MovieID  INT,
    @Score    TINYINT,
    @Review   NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;      -- any runtime error rolls the whole transaction back

    IF NOT EXISTS (SELECT 1 FROM Viewers WHERE ViewerID = @ViewerID)
        THROW 50001, 'Viewer not found.', 1;
    IF NOT EXISTS (SELECT 1 FROM Movies WHERE MovieID = @MovieID)
        THROW 50002, 'Movie not found.', 1;
    IF @Score NOT BETWEEN 1 AND 10
        THROW 50003, 'Score must be between 1 and 10.', 1;

    BEGIN TRANSACTION;

        -- UPDLOCK + HOLDLOCK stops two sessions both deciding "no row yet" and both inserting
        UPDATE Ratings WITH (UPDLOCK, HOLDLOCK)
        SET    Score   = @Score,
               Review  = ISNULL(@Review, Review),
               RatedAt = CAST(GETDATE() AS DATE)
        WHERE  ViewerID = @ViewerID AND MovieID = @MovieID;

        IF @@ROWCOUNT = 0
            INSERT INTO Ratings (ViewerID, MovieID, Score, Review)
            VALUES (@ViewerID, @MovieID, @Score, @Review);

    COMMIT;

    SELECT m.Title, st.RatingCount, st.AvgScore     -- trigger has already refreshed these
    FROM   Movies m
    JOIN   MovieStats st ON st.MovieID = m.MovieID
    WHERE  m.MovieID = @MovieID;
END
GO

-- Recommend movies: find viewers whose ratings are close to yours (3+ shared movies,
-- average gap <= 1.5), then suggest the movies THEY scored 8+ that YOU haven't rated.
CREATE OR ALTER PROCEDURE usp_Recommend
    @ViewerID INT,
    @Top      INT = 5
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM Viewers WHERE ViewerID = @ViewerID)
        THROW 50001, 'Viewer not found.', 1;

    ;WITH Similar AS (
        SELECT  b.ViewerID AS OtherID
        FROM    Ratings a
        JOIN    Ratings b ON b.MovieID = a.MovieID AND b.ViewerID <> a.ViewerID
        WHERE   a.ViewerID = @ViewerID
        GROUP BY b.ViewerID
        HAVING  COUNT(*) >= 3
           AND  AVG(ABS(CAST(a.Score AS DECIMAL(5,2)) - b.Score)) <= 1.5
    )
    SELECT TOP (@Top)
            m.Title,
            m.ReleaseYear,
            COUNT(*) AS LikedBySimilarViewers,
            CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS TheirAvgScore
    FROM    Similar s
    JOIN    Ratings r ON r.ViewerID = s.OtherID AND r.Score >= 8
    JOIN    Movies  m ON m.MovieID  = r.MovieID
    WHERE   NOT EXISTS (SELECT 1 FROM Ratings mine
                        WHERE mine.ViewerID = @ViewerID AND mine.MovieID = r.MovieID)
    GROUP BY m.MovieID, m.Title, m.ReleaseYear
    ORDER BY LikedBySimilarViewers DESC, TheirAvgScore DESC, m.Title;
END
GO

-- Try them out:
-- EXEC usp_Recommend @ViewerID = 1;                                  -- Thabo: expect Parasite and Whiplash
-- EXEC usp_RateMovie @ViewerID = 11, @MovieID = 6, @Score = 9, @Review = N'Loved it';   -- Chloe's first rating (insert)
-- EXEC usp_RateMovie @ViewerID = 11, @MovieID = 6, @Score = 10;      -- changes it (update); count stays the same
-- EXEC usp_RateMovie @ViewerID = 11, @MovieID = 6, @Score = 11;      -- fails: score out of range
-- SELECT * FROM MovieStats WHERE MovieID = 6;                         -- trigger kept this in sync
-- DELETE FROM Ratings WHERE ViewerID = 11;                            -- trigger refreshes again

/* =====================================================================
   8. PRACTICE CHALLENGES (try these yourself - answers below)
   ---------------------------------------------------------------------
   C1. Every viewer's FAVOURITE movie (highest score; show ties too).
   C2. Ratings that are 2 or more points above that movie's average.
   C3. Genre with the highest average score (genre needs at least 5 ratings).
   C4. Viewers who rated EVERY film by Christopher Nolan (relational division).
   C5. For each viewer, their most recent rating and how many days ago it was
       (hint: ROW_NUMBER partitioned by viewer).
   C6. Movies where the two most recent ratings are both below the
       movie's overall average (a "declining" movie) - hint: ROW_NUMBER + conditional aggregation.
   ===================================================================== */



-- C1
SELECT v.Username, m.Title, x.Score
FROM (SELECT ViewerID, MovieID, Score,
             RANK() OVER (PARTITION BY ViewerID ORDER BY Score DESC) AS rk
      FROM Ratings) x
JOIN Viewers v ON v.ViewerID = x.ViewerID
JOIN Movies  m ON m.MovieID  = x.MovieID
WHERE x.rk = 1
ORDER BY v.Username, m.Title;

-- C2
SELECT v.Username, m.Title, r.Score, st.AvgScore
FROM Ratings r
JOIN Viewers v    ON v.ViewerID = r.ViewerID
JOIN Movies  m    ON m.MovieID  = r.MovieID
JOIN MovieStats st ON st.MovieID = r.MovieID
WHERE r.Score - st.AvgScore >= 2
ORDER BY r.Score - st.AvgScore DESC;

-- C3
SELECT TOP (1) g.Name AS Genre, COUNT(*) AS Ratings,
       CAST(AVG(CAST(r.Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS AvgScore
FROM Genres g
JOIN MovieGenres mg ON mg.GenreID = g.GenreID
JOIN Ratings r      ON r.MovieID  = mg.MovieID
GROUP BY g.GenreID, g.Name
HAVING COUNT(*) >= 5
ORDER BY AvgScore DESC;

-- C4
SELECT v.Username
FROM Viewers v
JOIN Ratings  r ON r.ViewerID  = v.ViewerID
JOIN Movies   m ON m.MovieID   = r.MovieID
JOIN Directors d ON d.DirectorID = m.DirectorID
WHERE d.Name = N'Christopher Nolan'
GROUP BY v.ViewerID, v.Username
HAVING COUNT(DISTINCT m.MovieID) =
       (SELECT COUNT(*) FROM Movies mm
        JOIN Directors dd ON dd.DirectorID = mm.DirectorID
        WHERE dd.Name = N'Christopher Nolan');

-- C5
SELECT Username, Title, Score, RatedAt, DATEDIFF(DAY, RatedAt, CAST(GETDATE() AS DATE)) AS DaysAgo
FROM (SELECT v.Username, m.Title, r.Score, r.RatedAt,
             ROW_NUMBER() OVER (PARTITION BY r.ViewerID ORDER BY r.RatedAt DESC, r.RatingID DESC) AS rn
      FROM Ratings r
      JOIN Viewers v ON v.ViewerID = r.ViewerID
      JOIN Movies  m ON m.MovieID  = r.MovieID) x
WHERE rn = 1;

-- C6
WITH Recent AS (
    SELECT MovieID, Score,
           ROW_NUMBER() OVER (PARTITION BY MovieID ORDER BY RatedAt DESC, RatingID DESC) AS rn
    FROM Ratings
)
SELECT m.Title, st.AvgScore,
       CAST(AVG(CAST(rc.Score AS DECIMAL(5,2))) AS DECIMAL(4,2)) AS AvgOfLatestTwo
FROM Recent rc
JOIN MovieStats st ON st.MovieID = rc.MovieID
JOIN Movies m      ON m.MovieID  = rc.MovieID
WHERE rc.rn <= 2
GROUP BY m.MovieID, m.Title, st.AvgScore
HAVING COUNT(*) = 2 AND MAX(rc.Score) < st.AvgScore;

