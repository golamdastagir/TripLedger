# TripLedger

**TripLedger is a collaborative travel finance and trip management application built with Flutter and Firebase.**

It is designed to make group travel finances easier to manage by bringing trips, budgets, contributions, expenses, members, invitations, friends, settlements, and activity tracking into one place.

Instead of relying on spreadsheets or manually calculating who owes whom, TripLedger maintains a shared trip ledger and uses a settlement engine to calculate simplified transfers between participants.

> **Status: Functional and deployable — currently under active development.**

## Core Concept

Group trips often involve dozens of financial transactions between multiple people. Tracking who paid, who contributed money, what was spent, and who ultimately owes whom can quickly become complicated.

TripLedger approaches this as a structured ledger system:

**Trip → Members → Contributions & Expenses → Balances → Settlement**

Every financial transaction is recorded against a trip, allowing the application to maintain accurate totals and calculate the final settlement between participants.

## Features

### Trip Management

- Create and manage trips
- Trip name, description, destination and travel dates
- Configurable trip budget
- Selectable base currency
- Trip settings
- Trip member management
- Trip deletion with confirmation
- Trip-specific financial ledger

### Expense Tracking

- Record expenses against a trip
- Categorize expenses
- Add optional notes
- Record custom date and time or automatically use the current time
- View expense history
- Track total spending
- View expenses separately from the main trip dashboard

### Contributions

- Record contributions from individual members
- Track how much each member has contributed
- Support manual date and time entry
- Automatically record the current date and time when no custom time is selected
- View contribution history
- Maintain total trip fund

### Financial Dashboard

Each trip provides an overview of:

- Budget
- Budget remaining
- Trip Fund
- Total Spent
- Cash Remaining
- Contribution history
- Expense history

The dashboard is designed to provide a quick overview of the financial state of a trip while keeping detailed transaction history accessible separately.

### Settlement Engine

TripLedger contains a dedicated settlement engine for calculating final balances between participants.

The settlement system:

- Calculates each member's financial position
- Determines who owes money
- Determines who should receive money
- Simplifies transfers between participants
- Minimizes unnecessary transactions
- Separates settlement calculation logic from the UI
- Provides a foundation for future settlement-related features

### Members

Trip members can be:

- Existing registered users
- Friends
- Manually added participants without an account

The member system supports:

- Member invitations
- Pending and active member states
- Friend-based member suggestions
- Email-based invitations
- Removing members
- Linking previously manual participants to registered accounts

Registered users receive appropriate account-related functionality, while manually added participants can still participate in trip financial tracking.

### User Accounts

TripLedger uses Firebase Authentication and user profiles.

Profiles support:

- Full name
- Profile picture
- Email
- Date of birth
- Gender
- Bio / notes
- Friend count

Users can edit their profile information and manage their account.

### Friends

The application includes a friend system allowing users to:

- Search for registered users by email
- View user profiles
- Send friend requests
- Receive friend requests
- Accept requests
- Decline requests
- Manage their friends list

### Invitations

TripLedger supports invitations for collaborative trips.

Users can receive invitations and accept or decline them.

Trip members can transition from:

**Pending → Active**

when an invited registered user accepts the invitation.

### Home Dashboard

The application is being structured around a dedicated home experience rather than using the trip list as the application's primary screen.

The home dashboard is intended to provide:

- User greeting
- Trip overview
- Recent trips
- Friend information
- Pending requests
- Pending invitations
- Settlement information
- Recent activity

### Navigation

The application uses a centralized application shell with access to:

- Home
- Trips
- Friends
- Profile

The Trips section contains the user's trip list, while individual trips open their dedicated trip dashboard.

## Data Architecture

TripLedger uses Cloud Firestore as its primary backend.

The core data model is centered around trips and their related collections.

Conceptually:

```text
users
  └── user profile

trips
  ├── trip information
  ├── members
  └── ledger
       ├── contributions
       └── expenses

friend relationships
friend requests
trip invitations
```

Financial transactions are stored in the trip ledger rather than relying solely on calculated UI values.

Trip-level totals are maintained alongside ledger entries to allow efficient dashboard rendering.

## Architecture

The project separates major responsibilities into different layers.

### Presentation Layer

Responsible for:

- Screens
- Widgets
- Navigation
- User interaction
- Dashboard presentation

### Feature Layer

Contains feature-specific application logic such as:

- Trips
- Expenses
- Contributions
- Members
- Friends
- Invitations
- Profiles
- Settlements

### Domain / Model Layer

Contains structured models representing application data and financial concepts.

### Settlement Engine

Contains the core settlement calculation logic independently from the UI.

This separation allows settlement calculations to be tested and reused without depending on Flutter widgets.

### Integration Layer

Handles communication between the application features and backend services such as Firebase / Firestore.

### Validation and Safety

The application includes validation and safety mechanisms for financial operations and destructive actions.

Destructive actions require confirmation before execution.

## Technology Stack

- **Flutter**
- **Dart**
- **Firebase Authentication**
- **Cloud Firestore**
- **Riverpod**
- **Firebase FlutterFire**
- **Git / GitHub**

## Development Approach

TripLedger is being developed as a real-world application rather than a simple demonstration project.

The project focuses on:

- Modular feature development
- Separation of business logic and UI
- Reusable domain models
- Firebase-backed data persistence
- Financial calculation correctness
- Validation of user input
- Clear application state management
- Scalable architecture
- Error handling
- Safe destructive operations

## Current Status

TripLedger is currently **functional and deployable**, but development is ongoing.

The core systems are implemented, including:

- Authentication
- User profiles
- Trips
- Trip members
- Contributions
- Expenses
- Ledger
- Budget tracking
- Settlement engine
- Friends
- Friend requests
- Trip invitations
- Navigation
- Firestore integration

Remaining work primarily consists of additional features, UI refinement, testing, optimization, and resolving smaller bugs discovered during development.

The application has **not yet been published to Google Play**.

## Screenshots

Screenshots will be added as the application UI reaches its final portfolio-ready state.

Planned screenshots include:

- Home Dashboard
- Trip List
- Trip Dashboard
- Add Expense
- Add Contribution
- Expense History
- Contribution History
- Settlement Screen
- Friends
- Friend Requests
- Profile
- Trip Members
- Trip Settings

## Setup

### Requirements

- Flutter SDK
- Dart SDK
- Android Studio or VS Code
- Firebase project
- Firebase Authentication
- Cloud Firestore

### Install Dependencies

```bash
flutter pub get
```

### Configure Firebase

Create a Firebase project and enable:

- Firebase Authentication
- Cloud Firestore

Then configure the Flutter project using FlutterFire:

```bash
flutterfire configure
```

This generates the required local Firebase configuration files, such as:

```text
lib/firebase_options.dart
android/app/google-services.json
```

### Run

```bash
flutter run
```

## Security and Public Repository

Sensitive credentials and local configuration files should not be committed to the repository.

The repository intentionally excludes:

- Private API credentials
- Firebase service-account credentials
- Signing keys
- `.env` files
- Local machine paths
- Other private configuration

Developers should configure their own Firebase project when running the application locally.

## Project Goals

TripLedger is being developed with the goal of becoming a complete group travel finance platform rather than simply an expense calculator.

Future development may include:

- Advanced financial analytics
- Charts and visual spending analysis
- Improved offline support
- More detailed trip activity
- Additional settlement functionality
- Enhanced notifications
- More robust testing
- Performance optimization
- Further UI/UX refinement
- Production deployment

## Portfolio Context

TripLedger demonstrates practical experience with:

- Flutter application development
- Firebase integration
- Authentication
- Cloud Firestore data modeling
- State management
- CRUD operations
- Financial data processing
- Business logic design
- Settlement algorithms
- Multi-user collaboration
- Invitation systems
- Data validation
- Modular application architecture

The project is being continuously developed and refined as a real-world portfolio application.
