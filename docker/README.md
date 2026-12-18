# Movies Server

A simple HTTP server for watching local movies in Kodi over your home network.
Runs on Docker Engine on Linux or OrbStack on macOS. The container mounts the
selected folder read-only and provides a browsable file index and HTTP Range support for seeking.

## Setup

From the repository root, enter the Docker directory and create your settings file.

```sh
cd docker
cp .env.example .env
```

Set `BIND_IP` in `.env` to the host's LAN IPv4 address. On Linux, use
`ip -br -4 addr` and look for the interface connected to your home network.
On macOS, look in System Settings → Wi-Fi → Details → TCP/IP. The default
`127.0.0.1` allows access from the host only.

Set `MOVIES_DIR` to the absolute path of the folder, such as `/srv/hdd/movies`.
The default is `$HOME/Movies`. If the folder is on a separate drive, mount the
drive before starting the container. Set `MOVIES_UID` and `MOVIES_GID` to the
numeric IDs of a user and group with access to the library. If your account
owns the folder, run `id -u` and `id -g` to get those IDs. The defaults `501:20`
are for macOS.
Local settings in `.env` are excluded from Git.

## Create the server

Run the following command from `docker/` on a Linux host with Docker Engine:

```sh
docker compose up -d --build
```

On macOS, start OrbStack first and select its Docker context:

```sh
docker --context orbstack compose up -d --build
```

The build copies `nginx.conf` into the local image. The container keeps its port
and mount settings, so you can remove the local checkout after setup. Keep the
movie folder available at the path set by `MOVIES_DIR`.

## Start and stop

Run these commands from any directory. On OrbStack, add `--context orbstack`
after `docker`, or use the OrbStack app to start or stop the **movies** container
under **movies-server**.

```sh
docker stop movies-server-movies-1
docker start movies-server-movies-1
```

Automatic restarts are disabled (`restart: "no"`), so start the server manually
after restarting Docker or OrbStack.

To recreate the server after reinstalling the host OS or removing the container,
clone the repo, set up `.env` again, and run the build command above. Use the
same command from `docker/` after editing `.env` or `nginx.conf`.
To remove the container, run `docker compose down` from `docker/` with the same
Docker context used for setup. Your movie files remain untouched.

## Kodi

Add `http://<BIND_IP>:8765/` as an HTTP source under
Videos → Files → Add videos → Browse → Add network location
(protocol: Web server directory / HTTP). If you changed `PORT`, use that port instead.
No username or password is required. An existing source using the same URL will keep working.
If you also run the native Mac app, add each host's URL as a separate source in
Kodi. Both hosts can use port 8765 and a folder named `movies`.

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

Reserve the host's LAN address on your router to keep the Kodi source URL stable.
If the address changes, update both `.env` and the Kodi source, then run
the build command for your host from `docker/`.

## Updating nginx

The base nginx image is pinned by digest for reproducibility. To update it,
replace the digest in `Dockerfile` with the current digest of the official
`nginx:stable-alpine` image, then run the build command for your host.

## References

- [OrbStack and Docker Compose](https://docs.orbstack.dev/docker/)
- [Official nginx image](https://hub.docker.com/_/nginx)
