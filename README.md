# MovieAppSwift

A native iOS movie catalogue built with SwiftUI and powered by [The Movie Database (TMDB) API](https://developer.themoviedb.org/docs/getting-started).

Browse TMDB's official movie genres, discover movies by genre with infinite scrolling, search for genres and movies, and open any movie to see its details, user reviews, and YouTube trailers.

## Screenshots

| Genres | Search | Movies by genre |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-genres.png" width="240" alt="Genre list"> | <img src="docs/screenshots/02-search.png" width="240" alt="Search results for Star Wars"> | <img src="docs/screenshots/03-movies.png" width="240" alt="Action movies"> |

| Movie details | Reviews | Trailers | Dark Mode |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/04-details.png" width="200" alt="Movie details"> | <img src="docs/screenshots/05-reviews.png" width="200" alt="Movie reviews"> | <img src="docs/screenshots/06-trailers.png" width="200" alt="Movie trailers"> | <img src="docs/screenshots/07-details-dark.png" width="200" alt="Movie details in Dark Mode"> |

## Features

- **Genres**: TMDB's official movie genres, sorted alphabetically.
- **Search**: one search field finds genres (filtered on device, ignoring case and accents) and movies (searched through TMDB by title). Typing is debounced, so only the latest text is sent.
- **Discover by genre**: the most popular movies in a genre, with poster, title, release date and rating.
- **Infinite scrolling**: movie lists, search results and reviews load the next page as you near the end. Only one page request runs at a time, duplicate entries are dropped, loading stops at the last page, and a failed page can be retried without losing what is already shown.
- **Movie details**: backdrop, poster, title, release date, rating, genres, overview, runtime and status, plus previews of the top trailers and reviews.
- **Reviews**: author, date, rating and text, with long reviews collapsed behind "Show More".
- **Trailers**: YouTube videos only, official trailers first. Tapping one opens it in the YouTube app or the browser.
- **States everywhere**: every screen has loading, empty and error states with retry. Missing data (no poster, no date, no votes, no overview) shows a clear fallback instead of breaking the layout.
- **Dark Mode** and **Dynamic Type** through system colors and text styles.

## Tech stack

| Area | Choice |
| --- | --- |
| Language | Swift 6, strict concurrency, main-actor default isolation |
| UI | SwiftUI, `NavigationStack` |
| State | Observation (`@Observable`) |
| Architecture | Clean Architecture + MVVM |
| Concurrency | Swift Concurrency (`async`/`await`, typed throws) |
| Networking | `URLSession`, no third-party libraries |
| Images | `AsyncImage` with an enlarged shared `URLCache` |
| Dependency injection | Manual constructor injection from a single composition root |
| Tests | Swift Testing (unit and integration) |
| Dependencies | None (no Swift packages) |
| Minimum iOS | iOS 17, iPhone |

## Architecture

The app is split into three layers. Dependencies point inward: Presentation and Data both depend on Domain, and Domain depends on nothing.

```mermaid
flowchart LR
    subgraph Presentation
        V[SwiftUI Views] --> VM[ViewModels]
    end
    subgraph Domain
        UC[Use Cases] --> RP[Repository protocols]
        E[Entities]
    end
    subgraph Data
        R[Repositories] --> DS[Remote Data Sources] --> NC[NetworkClient] --> API[(TMDB API)]
        DTO[DTOs] -.maps to.-> E
    end
    VM --> UC
    R -.implements.-> RP
    CR[CompositionRoot] -.builds.-> VM
    CR -.builds.-> R
```

- **Domain** (`MovieAppSwift/Domain`): plain entities (`Movie`, `MovieDetails`, `Review`, `MovieVideo`, `Genre`), repository protocols, and use cases that hold the business rules, such as sorting genres, ordering trailers, and rejecting invalid IDs or blank search queries before any request.
- **Data** (`MovieAppSwift/Data`): a reusable `NetworkClient` (authorized GET requests, status code checks, JSON decoding, timeouts, error mapping), TMDB endpoints, Decodable DTOs kept separate from domain entities, remote data sources, and repositories that map network errors to the app's `AppError`.
- **Presentation** (`MovieAppSwift/Presentation`): one `@Observable` ViewModel per screen, holding its state and pagination logic. Views only render state and forward user actions. Navigation goes through an `AppRouter` that owns the `NavigationStack` path, so ViewModels never touch views.
- **App** (`MovieAppSwift/App`): the entry point, configuration loading, and `CompositionRoot`, which creates the whole object graph and injects every dependency through initializers.

```
MovieAppSwift/
├── App/            Entry point, CompositionRoot, configuration
├── Domain/         Entities, Errors, Repositories (protocols), UseCases
├── Data/           API (endpoints, image URLs), DTOs, DataSources, Network, Repositories
└── Presentation/   Common, Navigation, Root, Genres, Search, Movies,
                    MovieDetails, Reviews, Trailers
MovieAppSwiftTests/ Unit and integration tests, plus test doubles
Configuration/      xcconfig files and Info.plist (credentials come from .env)
```

## TMDB API

The app uses these TMDB endpoints:

| Feature | Endpoint | Docs |
| --- | --- | --- |
| Genres | `GET /genre/movie/list` | [Movie genres](https://developer.themoviedb.org/reference/genre-movie-list) |
| Discover by genre | `GET /discover/movie` | [Discover movies](https://developer.themoviedb.org/reference/discover-movie) |
| Search | `GET /search/movie` | [Search movies](https://developer.themoviedb.org/reference/search-movie) |
| Details | `GET /movie/{movie_id}` | [Movie details](https://developer.themoviedb.org/reference/movie-details) |
| Reviews | `GET /movie/{movie_id}/reviews` | [Movie reviews](https://developer.themoviedb.org/reference/movie-reviews) |
| Trailers | `GET /movie/{movie_id}/videos` | [Movie videos](https://developer.themoviedb.org/reference/movie-videos) |
| Posters and backdrops | `image.tmdb.org` | [Image basics](https://developer.themoviedb.org/docs/image-basics) |

More: [Getting started](https://developer.themoviedb.org/docs/getting-started) · [Authentication](https://developer.themoviedb.org/docs/authentication-application) · [API reference](https://developer.themoviedb.org/reference/intro/getting-started)

## Run the app with your own API key

### Requirements

- macOS with Xcode 26 or later (the project uses Swift 6.2 features; it is developed with Xcode 27)
- An iOS 17+ simulator or iPhone
- A free TMDB account

### 1. Get a TMDB API Read Access Token

1. Sign up at [themoviedb.org](https://www.themoviedb.org/signup) and verify your email.
2. Open [Settings → API](https://www.themoviedb.org/settings/api) and request an API key (choose the developer option and fill in the short form).
3. Copy the **API Read Access Token**, the long token that starts with `eyJ`.

> The app sends this token as a `Bearer` header. The shorter **API Key** (v3) will not work.

### 2. Add the token to a local `.env` file

```bash
git clone https://github.com/yusufC248/MovieAppSwift.git
cd MovieAppSwift
cp .env.example .env
```

Open `.env` and replace the placeholder with your token:

```
TMDB_ACCESS_TOKEN=eyJhbGciOi...your-token...
```

Keep the format exactly `KEY=value`: no quotes and no spaces around `=`. `.env` is git-ignored, so the token never gets committed.

How it reaches the app: `.env` is included by `Configuration/Development.xcconfig` (Debug) and `Configuration/Production.xcconfig` (Release). From there the value goes into `Info.plist`, where `AppConfiguration` reads it at launch. No credential is written in source code. If the token is missing, the app shows a configuration error instead of crashing.

### 3. Build and run

1. Open `MovieAppSwift.xcodeproj` in Xcode.
2. Select the `MovieAppSwift` scheme and an iPhone simulator.
3. Press **⌘R**.

If you edit `.env` later, run **Product → Clean Build Folder** (⇧⌘K) so Xcode picks up the new value.

### Run the tests

Press **⌘U** in Xcode, or run:

```bash
xcodebuild test \
  -project MovieAppSwift.xcodeproj \
  -scheme MovieAppSwift \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

The tests stub the network, so they don't call TMDB. One test, `appBundleProvidesConfiguration`, checks that the token from `.env` made it into the app bundle, so it fails if `.env` is missing.

### Open a screen directly (Debug builds only)

Debug builds accept launch arguments that open the app on a given screen. They were used to take the screenshots above and are compiled out of Release builds:

```bash
xcrun simctl launch booted com.yusuf.movieappswift \
  -DebugStartRoutes "movies:28:Action|movieDetails:550|movieReviews:550:Fight Club"

xcrun simctl launch booted com.yusuf.movieappswift -DebugSearchText "star wars"
```

Route forms are `movies:<genreID>:<name>`, `movieDetails:<movieID>`, `movieReviews:<movieID>:<title>` and `movieTrailers:<movieID>:<title>`. See `MovieAppSwift/App/DebugLaunchOptions.swift`.

## Suggestions for future work

- **Keep the token off the device.** Any app that calls TMDB directly ships its token inside the app bundle, where it can be extracted. For a public release, put a small proxy server between the app and TMDB that holds the token and adds rate limiting.
- **Better image caching.** `AsyncImage` relies on `URLCache` and can reload images when rows are recycled. A dedicated image pipeline (for example [Nuke](https://github.com/kean/Nuke)) would add memory caching, prefetching and downsampling for smoother scrolling.
- **Localization.** Send TMDB's `language` parameter based on the device locale and localize the app's own strings with a String Catalog.
- **Offline support.** Cache genres and recently viewed movies (for example with SwiftData) so the app is useful without a connection.
- **UI tests and CI.** Add an XCUITest target for the main flows, and run the build and tests on every pull request with GitHub Actions or Xcode Cloud.
- **Deep links.** Turn the debug launch routes into real `movieapp://movie/550` links for sharing and Spotlight.
- **iPad and larger layouts.** The app is iPhone-only today. A `NavigationSplitView` layout would suit iPad and Mac Catalyst.
- **More from TMDB.** Cast and crew, similar movies, and where to watch.
- **Accessibility pass.** Check every screen with VoiceOver and the largest Dynamic Type sizes.
- **In-app trailers.** Play trailers inside the app instead of handing off to YouTube.

## Attribution

This product uses the TMDB API but is not endorsed or certified by TMDB. Movie data, posters and backdrops come from [The Movie Database](https://www.themoviedb.org). See TMDB's [logos and attribution guidelines](https://www.themoviedb.org/about/logos-attribution).
