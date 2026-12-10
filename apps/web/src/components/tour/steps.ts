/**
 * The guided tour's text. Plain English: short sentences, one idea each, and one word for one
 * thing ("pro", "request", "offer", "booking", "deposit"). Words in quotes are the exact labels
 * on the screen; if a label changes in the app, change it here too.
 */
export type TourStep = {
  key: string;
  /** CSS selector of the part to point at. The first match that is on the screen is used. */
  target?: string;
  /** Show this step only when its target is on the screen. */
  needsTarget?: boolean;
  title: string;
  body: string[];
  /** A link to the part, for when it is not on the screen (for example on a phone). */
  open?: { href: string; label: string };
};

export type TourRole = 'client' | 'pro';

const part = (key: string) => `[data-tour="${key}"]`;

const DONE: TourStep = {
  key: 'done',
  target: part('help'),
  title: 'You’re ready',
  body: ['To see this tour again, tap "Help" at the top of the screen.'],
};

export const CLIENT_TOUR: TourStep[] = [
  {
    key: 'welcome',
    title: 'Welcome to SMOMO',
    body: ['SMOMO helps you find a beauty pro and book them.', 'This short tour shows you the main parts of the app. It takes about a minute.'],
  },
  {
    key: 'home',
    target: part('home'),
    title: 'Home',
    body: ['Home shows your requests and your bookings.', 'Come back here to see what’s new.'],
  },
  {
    key: 'discover',
    target: part('discover'),
    title: 'Discover: find a pro',
    body: ['Use "Discover" to find pros near you.', 'Choose a service, for example hair or nails. Then tap a pro to see their work and prices.'],
  },
  {
    key: 'post',
    target: part('post'),
    title: 'Post a request',
    body: [
      'Not sure which pro to choose? Post a request.',
      'Say what you’d like, where, and your budget. Choose "At my home" if you want the pro to come to you.',
      'Pros near you then send you offers.',
    ],
    open: { href: '/app/request/new', label: 'Post a request' },
  },
  {
    key: 'offers',
    title: 'Choose an offer',
    body: ['Offers from pros show on your request.', 'Compare them, then tap "Accept offer" on the one you like. That makes a booking.'],
  },
  {
    key: 'deposit',
    title: 'Pay the deposit',
    body: ['Some pros ask for a deposit.', 'Pay the pro directly with PayShap, then type the payment reference on the booking.', 'SMOMO never holds your money.'],
  },
  {
    key: 'chats',
    target: part('chats'),
    title: 'Chats',
    body: ['After you book, message your pro here.', 'Agree on the details, like the time and the place.'],
  },
  {
    key: 'profile',
    target: part('profile'),
    title: 'Profile',
    body: ['Change your name, photo and mobile number here.', 'Do you offer beauty services? Tap "Become a provider".'],
  },
  DONE,
];

export const PRO_TOUR: TourStep[] = [
  {
    key: 'welcome',
    title: 'Welcome to SMOMO for pros',
    body: ['SMOMO brings clients to you.', 'This short tour shows you the main parts of the app. It takes about a minute.'],
  },
  {
    key: 'studio',
    target: part('studio'),
    title: 'Your studio',
    body: [
      'Set up your studio first: your business name, the services you do and where you work.',
      'Clients see these on your public profile.',
    ],
  },
  {
    key: 'console',
    title: 'The Console runs your business',
    body: [
      'Once your studio is set up, the "Console" button opens your business tools.',
      'There you add prices and photos, answer requests under "Offers", and see your "Bookings" and "Earnings".',
    ],
  },
  {
    key: 'deposit',
    title: 'Check the deposit',
    body: [
      'Clients pay deposits straight to your PayShap number. Add it when you set up your studio.',
      'When a client says they’ve paid, check your bank first. Then confirm it on the booking.',
    ],
  },
  {
    key: 'chats',
    target: part('chats'),
    title: 'Chats',
    body: ['After a client books you, message them here.', 'Agree on the details, like the time and the place.'],
  },
  {
    key: 'profile',
    target: part('profile'),
    title: 'Profile',
    body: ['Change your name, photo and mobile number here.'],
  },
  DONE,
];

export const TOURS: Record<TourRole, TourStep[]> = { client: CLIENT_TOUR, pro: PRO_TOUR };
