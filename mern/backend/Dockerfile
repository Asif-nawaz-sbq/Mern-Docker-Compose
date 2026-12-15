# Base image: Node.js 20 on Alpine Linux (small, ~50MB)
FROM node:20-alpine

# All following commands run inside /app in the container
WORKDIR /app

# Copy only the package files first (see note below)
COPY package*.json ./

# Install exact versions from package-lock.json, skip dev-only packages
RUN npm ci --omit=dev

# Amazon RDS certificate bundle, so the app can verify it's really talking to RDS over SSL
ADD https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem /app/rds-ca.pem
RUN chmod 644 /app/rds-ca.pem

# Now copy the rest of the source code
COPY . .

# Document that the app listens on port 5050
EXPOSE 5050

# The command that runs when the container starts
CMD ["node", "server.js"]