# Movies Server

Browse and stream local movies over HTTP on a trusted home network. Add the server URL
to Kodi or another player that supports HTTP directory listings and seeking.

- [Docker](docker/) runs nginx with read-only access to a movie folder. Use Docker Compose on a home server or OrbStack on macOS.

Anyone who can reach the server can read the shared files. Keep it off the public internet.
