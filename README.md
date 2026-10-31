# ollama-hub

One shared Ollama instance (Docker, NVIDIA GPU) for all projects.
Models listed in `models.txt` are pulled automatically on start and stored in the `ollama_data` volume.

## Setup (GPU machine)

Requires Docker and the NVIDIA Container Toolkit (`docker run --rm --gpus all ubuntu nvidia-smi` must work).

```bash
cp .env.example .env
make up                  # or: docker compose up -d --build
make logs                # watch model pulls, wait for "[entrypoint] ready"
```

Check:

```bash
make tags                # curl http://localhost:11434/api/tags
make ps                  # PROCESSOR column should say 100% GPU
```

## Makefile targets

| Target                 | Description                                            |
| ---------------------- | ------------------------------------------------------ |
| `make` / `make help`   | List all targets                                       |
| `make up`              | Build (if needed) and start in background              |
| `make build`           | Build the image only                                   |
| `make down`            | Stop and remove containers (keeps volume)              |
| `make stop`            | Stop containers without removing                       |
| `make start`           | Start existing containers                              |
| `make restart`         | Restart ollama (re-runs entrypoint / model pulls)      |
| `make logs`            | Follow ollama logs                                     |
| `make status`          | Show compose status                                    |
| `make tags`            | List models via the API                                |
| `make ps`              | Show running models (`ollama ps`)                      |
| `make pull`            | Restart so entrypoint re-checks / pulls models.txt     |
| `make models`          | Print `models.txt`                                     |
| `make shell`           | Interactive shell in the running container             |
| `make clean`           | Stop + remove containers, networks, **and** the volume |
| `make firewall-status` | Show `DOCKER-USER` iptables rules                      |

## Models

Edit `models.txt`, then `make restart`.

```text
# <model> [gpu]
qwen2.5:3b gpu      # also creates qwen2.5:3b-gpu (num_gpu 99, forces full GPU offload)
llama3.2:3b
nomic-embed-text
```

Use the `-gpu` variant on small GPUs: by default Ollama keeps a VRAM safety margin and may
offload only part of a 3B model, which leaves the rest on the CPU and is slower.
Remove a model: `docker exec ollama ollama rm <model>`.

## Allow only one LAN client

Docker-published ports bypass `ufw`, so filter in the `DOCKER-USER` chain.
Install this on the Ollama machine only (replace `192.168.0.108` with the client's IP).
The unit re-adds the rule after reboot and after Docker restarts.

```bash
sudo tee /etc/systemd/system/ollama-firewall.service >/dev/null <<'UNIT'
[Unit]
Description=Restrict Ollama port 11434 to one LAN client
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'iptables -C DOCKER-USER -p tcp -m conntrack --ctorigdstport 11434 --ctdir ORIGINAL ! -s 192.168.0.108 -j DROP 2>/dev/null || iptables -I DOCKER-USER -p tcp -m conntrack --ctorigdstport 11434 --ctdir ORIGINAL ! -s 192.168.0.108 -j DROP'
ExecStop=/bin/sh -c 'iptables -D DOCKER-USER -p tcp -m conntrack --ctorigdstport 11434 --ctdir ORIGINAL ! -s 192.168.0.108 -j DROP || true'

[Install]
WantedBy=multi-user.target
UNIT

sudo systemctl daemon-reload
sudo systemctl enable --now ollama-firewall.service
make firewall-status     # or: sudo iptables -L DOCKER-USER -n -v --line-numbers
```

Do not add this rule on the client machine: it would block that machine's own containers.
Reserve both machines' IPs in your router's DHCP settings.
Assumes Docker's `iptables` firewall backend (`docker info | grep -i firewall`).

## Use from another machine on the LAN

Endpoint: `http://<ollama-machine-ip>:11434`

### openGym

Admin → Set up the Coach → OpenAI-compatible endpoint → Endpoint `http://<ollama-machine-ip>:11434` → pick `qwen2.5:3b-gpu` → Test the Coach.
Use the IP, not a `.local` name (containers usually cannot resolve mDNS).
For slow runs, raise `COACH_JOB_TIMEOUT_MS` in openGym's `.env`.

## Use from other containers on the same machine

```yaml
services:
  app:
    environment:
      OLLAMA_BASE_URL: http://ollama:11434
    networks: [ollama-net]

networks:
  ollama-net:
    external: true
```

(OpenAI-compatible base URL: `http://ollama:11434/v1`)

## Notes

- With 4 GB VRAM (desktop uses ~0.8 GB), stick to ~3B models at Q4. Larger ones spill to CPU and get slow.
- `OLLAMA_KEEP_ALIVE=-1` keeps a model loaded, which holds ~3.2 GB of VRAM. Run `make stop` (or `docker compose stop`) before gaming.
- Use one 3B model at a time; two will not fit fully in 4 GB.
- `OLLAMA_CONTEXT_LENGTH` (default 12288 here) matters: Ollama silently truncates prompts that exceed roughly half the context window. openGym's Coach sends a ~5.7k-token prompt, so the 4096 default truncated it and the model ran away. Check `make logs | grep truncating` (or `docker compose logs ollama | grep truncating`).
- Ollama has no auth. Do not expose it beyond your LAN.
