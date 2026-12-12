# ---------- Stage 1: build the React app ----------
FROM node:20-alpine AS build
WORKDIR /app

# Skip the big Cypress test-tool download (not needed to build)
ENV CYPRESS_INSTALL_BINARY=0

# Install packages first (cached layer, same trick as the backend)
COPY package*.json ./
RUN npm ci

# Copy source code and build static files into /app/dist
COPY . .
RUN npm run build

# ---------- Stage 2: serve with nginx ----------
FROM nginx:alpine

# Use our nginx config instead of the default one
COPY nginx.conf /etc/nginx/conf.d/default.conf

# Copy ONLY the built files from stage 1
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80