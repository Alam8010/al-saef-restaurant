// Which access levels may open which areas (shared by server and client code).
export const ACCESS = {
  dashboard: ['owner', 'cashier'],
  pos: ['owner', 'cashier', 'waiter'],
  orders: ['owner', 'cashier', 'waiter'],
  payments: ['owner', 'cashier'],
  kitchen: ['owner', 'cashier', 'waiter', 'kitchen'], // everyone can SEE the kitchen board
  cooking: ['owner', 'kitchen'],                       // only the kitchen marks orders preparing / ready
  menu: ['owner', 'cashier'],
  menu_edit: ['owner'],
  customers: ['owner', 'cashier'],
  staff: ['owner'],
  payroll: ['owner'],
  reports: ['owner'],
  corrections: ['owner'],
};

export const HOME = { owner: '/staff/dashboard', cashier: '/staff/dashboard', waiter: '/staff/pos', kitchen: '/staff/kitchen' };

export function can(user, area) {
  return !!user && ACCESS[area].includes(user.access_level);
}
