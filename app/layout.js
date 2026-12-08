import { Fraunces, Inter } from 'next/font/google';
import './globals.css';

const serif = Fraunces({ subsets: ['latin'], weight: ['500', '600'], style: ['normal', 'italic'], variable: '--font-serif' });
const sans = Inter({ subsets: ['latin'], weight: ['400', '500', '600', '700'], variable: '--font-sans' });

export const metadata = {
  title: { default: 'Al-Saef Hotel — Afghan Cuisine', template: '%s — Al-Saef' },
  description: 'Al-Saef Hotel: Kabuli pulao, rosh and charcoal boti near the bus terminal. Dine in or order on Foodpanda.',
};

export default function RootLayout({ children }) {
  return (
    <html lang="en" className={`${serif.variable} ${sans.variable}`}>
      <body>{children}</body>
    </html>
  );
}
