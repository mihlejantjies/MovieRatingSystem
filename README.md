# MovieRatingSystem

# Movie Rating System (SQL Server, intermediate)

A practice database for rating movies. It is built to teach intermediate T-SQL: weighted ratings, window functions, self-joins, a trigger and stored procedures.

**File:** `MovieRatings.sql`
**Database created:** `MovieDB`
**Dialect:** Microsoft SQL Server (T-SQL). It uses `STRING_AGG`, so you need SQL Server 2017 or newer, or Azure SQL.

> The film titles and directors are real. The viewers and their ratings are made up.

---

## How to run it

1. Open `MovieRatings.sql` in SQL Server Management Studio (SSMS) or Azure Data Studio.
2. Run the **whole file** once (F5). It drops and recreates `MovieDB` each time, so you can re-run it whenever you want a clean slate.
3. After that you can highlight and run any single query from sections 5 and 6. Each one declares its own variables.

Rating dates are generated relative to today, so monthly queries and "days ago" results always look current.

---

## The data model

```
Directors 1───< Movies >───< MovieGenres >───< Genres
                  │
                  ├───< Ratings >─── Viewers
                  │
                  └─── 1:1 ─── MovieStats   (cached totals, kept up to date by a trigger)
```

| Table | What it holds | Notes |
|---|---|---|
| `Directors` | One row per director | Name is unique |
| `Genres` | Drama, Crime, Action, Sci-Fi... | Name is unique |
| `Movies` | Title, year, runtime, director | `(Title, ReleaseYear)` is unique |
| `MovieGenres` | Which genres each movie has | Link table. Primary key is `(MovieID, GenreID)` |
| `Viewers` | Username, email, country, join date | Username and email are unique |
| `Ratings` | Score 1 to 10, optional review, date | `UNIQUE (ViewerID, MovieID)` means one rating per viewer per movie. `CHECK` keeps scores between 1 and 10 |
| `MovieStats` | Rating count and average per movie | Not edited by hand. The trigger maintains it |

### Sample data

- 15 movies, 13 directors, 10 genres, 11 viewers and 54 ratings.
- Built-in edge cases to test your queries against:
  - **Spirited Away** has a single rating (a 10). Its plain average looks perfect, but one vote isn't trustworthy.
  - **Whiplash** has two ratings (10 and 9).
  - **Dune: Part Two** has no ratings at all.
  - **The Room** is the cult favourite with low, scattered scores.
  - **Viewer `chloe_a`** has not rated anything.

---

## Database objects

| Object | Type | What it does |
|---|---|---|
| `trg_Ratings_RefreshStats` | Trigger on `Ratings` | After any insert, update or delete, recalculates `MovieStats` for the affected movies only |
| `vw_MovieLeaderboard` | View | Each rated movie with its plain average and its **weighted score** |
| `usp_RateMovie` | Stored procedure | Adds a rating, or changes the viewer's existing one (an "upsert"), inside a transaction |
| `usp_Recommend` | Stored procedure | Suggests movies you haven't rated, based on viewers with similar taste |

### The weighted score

A plain average lets a movie with one 10/10 beat a movie with fifty ratings averaging 9.5. The weighted score fixes that:

```
WeightedScore = (v / (v + m)) * R  +  (m / (v + m)) * C
```

| Symbol | Meaning | Value here |
|---|---|---|
| `v` | This movie's number of ratings | per movie |
| `R` | This movie's average score | per movie |
| `m` | Votes needed before we trust the average | 3 |
| `C` | Average of all ratings in the database | calculated |

With few votes, a movie is pulled toward `C`. With many votes, its own average takes over. This is the idea behind IMDb's Top 250 list.

---

## What's in the script

| Section | Contents |
|---|---|
| 1. Tables | Schema, keys, `CHECK` and `UNIQUE` constraints, indexes |
| 2. Trigger | Keeps `MovieStats` in sync using the `inserted` and `deleted` tables |
| 3. Sample data | All the inserts. The trigger fills `MovieStats` as ratings go in |
| 4. View | `vw_MovieLeaderboard` |
| 5. Core questions | Q1 to Q6, below |
| 6. More queries | Intermediate extras, below |
| 7. Stored procedures | `usp_RateMovie`, `usp_Recommend` |
| 8. Challenges | 6 exercises, with the answers commented out |

### Section 5: core questions

| Query | Question | Technique |
|---|---|---|
| Q1 | Top 10 movies: plain rank vs weighted rank | View, `RANK()` |
| Q2 | The weighted score written out step by step | CTEs, `CROSS JOIN`, variables |
| Q3 | Movie list with all genres on one line | `STRING_AGG`, correlated subquery |
| Q4 | Best movie in each genre (min. 2 ratings) | `ROW_NUMBER() OVER (PARTITION BY ...)` |
| Q5 | How many 1s, 2s, 3s... each movie got | `PIVOT` |
| Q6 | Low / Mid / High buckets with a text bar chart | Conditional aggregation, `REPLICATE` |

### Section 6: more queries

| Question | Technique |
|---|---|
| Polarizing movies (people disagree) | `STDEV`, `HAVING` |
| Harsh vs generous raters | CTE, `CROSS JOIN` |
| Each rating vs its movie's average | Window `AVG() OVER (PARTITION BY ...)` |
| Monthly activity with a running average | `DATEFROMPARTS`, `ROWS UNBOUNDED PRECEDING` |
| Average score by decade | Integer division (`year / 10 * 10`) |
| Director leaderboard | `COUNT(DISTINCT ...)`, `HAVING` |
| Viewers with similar taste | Self-join with `a.ViewerID < b.ViewerID` |
| Viewers and movies with no ratings | `NOT EXISTS` |
| Does the trigger's cache match reality? | `OUTER APPLY` (should return **no rows**) |

---

## Try the procedures

```sql
-- Recommendations for thabo_n (ViewerID 1). Expect Parasite and Whiplash.
EXEC usp_Recommend @ViewerID = 1;

-- chloe_a rates Parasite (this inserts a new rating)
EXEC usp_RateMovie @ViewerID = 11, @MovieID = 6, @Score = 9, @Review = N'Loved it';

-- She changes her mind (this updates it; the rating count stays the same)
EXEC usp_RateMovie @ViewerID = 11, @MovieID = 6, @Score = 10;

-- Errors on purpose
EXEC usp_RateMovie @ViewerID = 11, @MovieID = 6, @Score = 11;   -- score out of range
EXEC usp_RateMovie @ViewerID = 99, @MovieID = 6, @Score = 7;    -- viewer not found

-- Watch the trigger do its job
SELECT * FROM MovieStats WHERE MovieID = 6;
DELETE FROM Ratings WHERE ViewerID = 11;
SELECT * FROM MovieStats WHERE MovieID = 6;                     -- refreshed again
```

### How `usp_Recommend` decides

1. Find other viewers who share at least 3 rated movies with you and whose scores are, on average, within 1.5 points of yours.
2. Take the movies those viewers scored 8 or higher.
3. Remove anything you have already rated.
4. Rank by how many similar viewers liked it, then by their average score.

---

## Practice challenges

Six exercises are at the end of the file, with answers commented out so you can try them first.

1. Every viewer's favourite movie (include ties).
2. Ratings that are 2 or more points above the movie's average.
3. The genre with the highest average score (min. 5 ratings).
4. Viewers who rated **every** Christopher Nolan film (relational division).
5. Each viewer's most recent rating and how many days ago it was.
6. "Declining" movies, where the latest ratings are below the movie's average.

---

## Concepts to take away

- **Weighted vs plain averages:** why vote count matters.
- **Window functions:** `ROW_NUMBER`, `RANK` and `AVG() OVER` let you rank and compare without collapsing rows.
- **Many-to-many with a link table:** and why joining genres into a rating query multiplies rows unless you aggregate separately.
- **Self-joins:** compare rows of the same table, using `<` so each pair appears once.
- **Triggers:** `inserted` and `deleted` hold the new and old rows. An `UPDATE` puts the old row in `deleted` and the new one in `inserted`.
- **Upserts with transactions:** `UPDATE`, then `INSERT` if `@@ROWCOUNT = 0`, with `UPDLOCK, HOLDLOCK` so two sessions can't both insert.
- **`NULL` handling:** `AVG` ignores `NULL`s, and `LEFT JOIN` keeps movies that have no ratings.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `STRING_AGG is not a recognized built-in function name` | You need SQL Server 2017+ (database compatibility level 140 or higher) |
| `Cannot drop database because it is currently in use` | The script already forces single-user mode. Close other windows connected to `MovieDB` and re-run |
| `Must declare the scalar variable "@MinVotes"` | You ran only part of a query. Highlight the `DECLARE` line as well |
| Dates look different from the descriptions | Ratings are dated relative to today, so months and days-ago values shift each day |
| The trigger-check query returns rows | The cache is out of sync. Re-run the whole script, then check whether you changed `MovieStats` by hand |
