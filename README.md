# Jagankumar Kothandan’s portfolio

The homepage and its three project sections live in `site/index.html`. The site uses `site/styles.css` and requires no JavaScript, build step, or external assets.

## Preview locally

From the portfolio directory, run:

```sh
python3 -m http.server 8000 --bind 127.0.0.1 --directory site
```

Open <http://127.0.0.1:8000/> on the same machine. Press Ctrl+C to stop the server. You can also open `site/index.html` directly in a browser.

## Draft deployment playbook

`deploy.yml` copies the two public files to `/var/www/portfolio` by default. It assumes an existing web server configured to serve that document root and an Ansible inventory with a `portfolio` host group. Keep your inventory and connection details outside this directory. The playbook uses privilege escalation on the target to write the document root.

```sh
ansible-playbook -i /path/to/your/inventory deploy.yml --syntax-check
ansible-playbook -i /path/to/your/inventory deploy.yml --check --diff
ansible-playbook -i /path/to/your/inventory deploy.yml
```

On a first deployment, check mode can report that the destination directory is missing because the directory task only simulates creating it. Override the destination with `-e portfolio_document_root=/path/to/document-root` if needed. The draft does not install or configure a web server.

## Publish an exact commit to an existing HTTPS site

Run the deployment script in its own Bash process so the caller receives the
status after cleanup. For the existing portfolio server, run as `maus`:

```sh
bash scripts/deploy-static.sh FULL_COMMIT_SHA /srv/www/jagan \
  /srv/apps/maus-workspace https://www.jagan.dynv6.net
```

Replace `FULL_COMMIT_SHA` with the full SHA of a commit available locally. The
web root must already contain `index.html` and `styles.css`, and the account
running the script must have write access to the web root and backup parent.
The script saves both previous files outside the web root, installs the two
files from the requested commit, and compares the HTTPS response bodies with
that commit. It restores the backup if installation or verification fails.

## Public hostname and DNS

The portfolio is served at <https://www.jagan.dynv6.net/>.
<https://jagan.dynv6.net/> redirects to the `www` hostname.

If the live site times out after the home connection changes addresses, check
the dynv6 zone for `jagan.dynv6.net`. Its A and AAAA records should point to the
current public ingress addresses, and `www` should remain a CNAME to the zone
apex. Keep the dynv6 update token outside Git. Once DNS resolves, verify the
apex redirect, the homepage, and the stylesheet over HTTPS:

```sh
curl -fsSI https://jagan.dynv6.net/
curl -fsS -o /dev/null https://www.jagan.dynv6.net/
curl -fsS -o /dev/null https://www.jagan.dynv6.net/styles.css
```
