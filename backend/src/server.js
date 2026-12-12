import { createApp } from './app.js';
import { config } from './config.js';

const app = createApp();

app.listen(config.port, () => {
  console.log(
    `SUST SWE Society API listening on ${config.appBaseUrl} (${config.nodeEnv})`,
  );
});
