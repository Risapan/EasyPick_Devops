# EasyPick

React frontend, Node.js backend, MySQL database.

## Run on any computer (Windows, Mac or Linux)

You need Git and Docker (Docker Desktop on Windows/Mac), with Docker running.

```
git clone https://github.com/Risapan/EasyPick_Devops.git
cd EasyPick_Devops
docker compose up -d --build
```

Wait about a minute, then open http://localhost:5173. No `.env` file is needed.

Already cloned? Run `git pull`, then the `docker compose` command above.

Stop it with `docker compose down`. Your data is kept.

### If it doesn't start

| Problem | Fix |
|---|---|
| `Cannot connect to the Docker daemon` | Start Docker |
| `permission denied` on the Docker socket (Linux) | Add `sudo` before `docker` |
| `port is already allocated` | Stop whatever is using port 5173 or 8000 |
| `container name is already in use` | `docker rm -f easypick-frontend easypick-backend easypick-mysql` |
| Anything else | `docker compose logs` |

## Run the CI pipeline in Jenkins (Mac or Linux)

1. Install the plugins Pipeline, Git, Credentials Binding and Timestamper.
2. New Item > Pipeline > Pipeline script from SCM > Git.
3. Repository `https://github.com/Risapan/EasyPick_Devops.git`, branch `*/main`.
4. **Script Path: `Jenkinsfile.ci`** (the plain `Jenkinsfile` is only for the EC2 server).
5. Save, then Build Now.

No credentials are required. Without a Docker Hub login, the push stage is skipped.
