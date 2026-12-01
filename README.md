# XO Arena

A premium, responsive Tic-Tac-Toe arena built with React, TypeScript, Vite and Supabase.

## Included

- **VS Intelligence:** deterministic full minimax search. The AI never loses with perfect play; a perfect human can force a draw.
- **Local Duel:** two players share one device.
- **Online rooms:** authenticated private rooms, six-character invite codes, invite links, realtime board sync, turn enforcement, reconnection via realtime subscription, and rematches.
- **Backend foundation:** Supabase Auth, profiles, rooms and match-history schema; RLS; atomic server-side SQL functions for joining, moves and rematches.
- Responsive dark esports interface for mobile and desktop.

## Run locally

1. Install Node.js 20+.
2. Run `npm install`.
3. Run `npm run dev`.
4. Open the local URL printed by Vite.

The AI and local modes work immediately. Online play requires a Supabase project.

## Activate online play

1. Create a project at https://supabase.com.
2. In the Supabase SQL Editor, run `supabase/migrations/0001_init.sql`.
3. In Supabase Project Settings → API, copy the Project URL and anon/public key.
4. Create `.env` in this project root:

   ```env
   VITE_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
   VITE_SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
   ```

5. In Supabase Authentication → URL Configuration, add your local URL and your eventual production URL to the allowed redirect URLs.
6. Enable Realtime for the `rooms` table if it is not already enabled by the migration.
7. Restart `npm run dev`.

**Security:** online moves are submitted through `play_room_move`, a PostgreSQL security-definer function that derives the player's mark from their authenticated identity, locks the room row, validates turn and square occupancy, computes the result, and commits atomically. Clients do not get direct UPDATE permission on rooms. Room joining and rematches also use validated RPC functions. Review the SQL and adapt rate limits/abuse controls before a large public launch.

## Deploy

### Vercel

1. Push this folder to a GitHub repository.
2. Import the repository into https://vercel.com.
3. Framework preset: Vite. Build command: `npm run build`. Output directory: `dist`.
4. Add `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in Project → Settings → Environment Variables.
5. Deploy, then add the production URL to Supabase Auth's allowed redirect URLs.

### Render Static Site

- Build command: `npm install && npm run build`
- Publish directory: `dist`
- Add the same two environment variables.
- Add a rewrite from `/*` to `/index.html` for SPA routing if you later add routes.

## Current product scope and honest launch notes

This is a working application codebase, not a hosted public URL. The online experience becomes active after you connect your own Supabase project and deploy the frontend to a hosting account. This workspace cannot create or deploy into your personal Vercel, Render, GitHub or Supabase accounts without their authorization.

The UI includes the competitive-product direction, but global matchmaking, public leaderboards, tournament brackets, spectator mode, chat, anti-cheat telemetry and persistent match-history writes are expansion work, not falsely represented as live features. The schema reserves a `matches` table for match-history implementation.
