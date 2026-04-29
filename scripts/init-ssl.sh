#!/bin/sh
# ---------------------------------------------------------------------------
# init-ssl.sh — First-time SSL certificate issuance for all domains
#
# Run this ONCE on a fresh server before starting the full nginx stack.
# DNS for both domains must already point to this server's IP.
#
# Usage:
#   chmod +x scripts/init-ssl.sh
#   ./scripts/init-ssl.sh
# ---------------------------------------------------------------------------

set -e

if [ -f .env ]; then
  export $(grep -v '^#' .env | grep -E '^(CABIN_DOMAIN|DEJAVU_DOMAIN|CERTBOT_EMAIL)=' | xargs)
fi

for var in CABIN_DOMAIN DEJAVU_DOMAIN CERTBOT_EMAIL; do
  eval val=\$$var
  if [ -z "$val" ]; then
    echo "ERROR: $var is not set in .env"
    exit 1
  fi
done

echo "Requesting certificates for: $CABIN_DOMAIN, $DEJAVU_DOMAIN"
echo "Notification email: $CERTBOT_EMAIL"
echo ""

mkdir -p ./data/certbot/www ./data/certbot/conf

# Start a temporary nginx to serve ACME challenges for both domains
docker run --rm -d \
  --name tmp-nginx \
  -p 80:80 \
  -v "$(pwd)/data/certbot/www:/var/www/certbot" \
  nginx:alpine \
  sh -c "mkdir -p /etc/nginx/conf.d && printf 'server { listen 80; location /.well-known/acme-challenge/ { root /var/www/certbot; } location / { return 200 \"ok\"; } }' > /etc/nginx/conf.d/default.conf && nginx -g \"daemon off;\""

echo "Temporary nginx started. Issuing certificates..."

issue_cert() {
  domain=$1
  docker run --rm \
    -v "$(pwd)/data/certbot/www:/var/www/certbot" \
    -v "$(pwd)/data/certbot/conf:/etc/letsencrypt" \
    certbot/certbot certonly \
    --webroot \
    --webroot-path=/var/www/certbot \
    --email "$CERTBOT_EMAIL" \
    --agree-tos \
    --no-eff-email \
    -d "$domain" \
    -d "www.$domain"
}

issue_cert "$CABIN_DOMAIN"
issue_cert "$DEJAVU_DOMAIN"

docker stop tmp-nginx

echo ""
echo "Certificates issued. Start the stack with:"
echo "  docker compose up -d"
