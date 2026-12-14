# Movies Server

A simple HTTP server for watching movies stored on your Mac in Kodi over your home network.
Runs on OrbStack using a local image built from the official nginx image.
Provides a browsable file index and HTTP Range support for seeking. Movies stay on your Mac;
the container mounts only the selected folder, with read-only access.

## Setup

From the repository root, enter the Docker directory and create your settings file.

```sh
cd docker
cp .env.example .env
```

Set `BIND_IP` in `.env` to your Mac's LAN IPv4 address. You can find it in
System Settings → Wi-Fi → Details → TCP/IP. By default, the server is accessible
only from the Mac itself.

`MOVIES_DIR` defaults to `$HOME/Movies`. The folder must already exist.
Set `MOVIES_UID` and `MOVIES_GID` to the folder owner's user and group IDs
(run `id -u` and `id -g` for your current user). The defaults are `501:20`.
Local settings in `.env` are excluded from Git.

## Create the server

Run the following commands from `docker/`. Start OrbStack first on macOS. On a home server with Docker Engine, omit `--context orbstack` throughout.

```sh
docker --context orbstack compose up -d --build
```

The build copies `nginx.conf` into the local image. The container keeps its port
and mount settings, so you can remove the local checkout after setup. Keep the
movie folder available at the path set by `MOVIES_DIR`.

## Start and stop

Use the OrbStack app to start or stop the **movies** container under
**movies-server**, or run these commands from any directory:

```sh
docker --context orbstack stop movies-server-movies-1
docker --context orbstack start movies-server-movies-1
```

Automatic restarts are disabled (`restart: "no"`), so start the server manually
after restarting Docker or OrbStack.

To recreate the server after reinstalling macOS or removing the container,
clone the repo, set up `.env` again, and run the build command above. Use the
same command from `docker/` after editing `.env` or `nginx.conf`.
To remove the container, run `docker --context orbstack compose down` from
`docker/`. Your movie files remain untouched.

## Kodi

Add `http://<BIND_IP>:8765/` as an HTTP source under
Videos → Files → Add videos → Browse → Add network location
(protocol: Web server directory / HTTP). If you changed `PORT`, use that port instead.
No username or password is required. An existing source using the same URL will keep working.

Add movies to the shared folder and refresh the directory in Kodi.
The server does not transcode video; format support depends on your TV and Kodi.

## Network access and Mac sleep

This server is intended for a trusted home network. Anyone who can reach the
configured address and port can read files in the shared folder. Do not expose
this port to the internet. Hidden paths and access through symbolic links are
blocked. The movie folder is mounted read-only to prevent writes from the container.

Your Mac and OrbStack must stay running during playback. The container does not
invoke macOS `caffeinate`. To prevent idle sleep while watching, run
`caffeinate -i` in a separate Terminal window and press Ctrl+C when finished.
Keep your laptop lid open.

Reserve your Mac's LAN address on your router to keep the Kodi source URL stable.
If the address changes, update both `.env` and the Kodi source, then run
`docker --context orbstack compose up -d --build`.

## Updating nginx

The base nginx image is pinned by digest for reproducibility. To update it,
replace the digest in `Dockerfile` with the current digest of the official
`nginx:stable-alpine` image, then run `docker --context orbstack compose up -d --build`.

## References

- [OrbStack and Docker Compose](https://docs.orbstack.dev/docker/)
- [Official nginx image](https://hub.docker.com/_/nginx)
