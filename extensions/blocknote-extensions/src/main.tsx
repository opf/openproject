import './main.css';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import App from './App.tsx';
import VanillaApp from './VanillaApp.tsx';

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>
);

createRoot(document.getElementById('vanilla-root')!).render(
  <StrictMode>
    <VanillaApp />
  </StrictMode>
);
