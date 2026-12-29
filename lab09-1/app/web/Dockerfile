FROM node:24-alpine
WORKDIR /app
COPY package.json server.js page.js ./
USER node
EXPOSE 8080
CMD ["node", "server.js"]
