/*
 * Vice Beach Roleplay - loading screen configuration.
 * City updates live in updates.js (not here).
 */
const LoadingScreenConfig = {
    server: {
        name: "Vice Beach Roleplay",
        tagline: "Serious roleplay on the Vice Beach strip",
        description: "A whitelisted-friendly FiveM city with realistic law enforcement, EMS, civilian careers, player-owned businesses, gangs and a living economy. Take your time, find your path and make your story."
    },

    // Ownership panel on the welcome side. Order: the two owners first (they get the big cards), then the directors.
    // owner: true = big card with the badge. reportsTo is shown on the card only when it is not the Main Owner.
    ownership: {
        title: "Ownership",
        note: "The people behind Vice Beach",
        footer: "Directors report to the Main Owner. The Store Manager reports to the Director of Sales.",
        members: [
            { name: "Huddy",         title: "Director of Development Services",  badge: "Main Owner",      owner: true, focus: "Development, infrastructure and server direction" },
            { name: "Carson",        title: "Director of Sales",                 badge: "Secondary Owner", owner: true, focus: "Sales, products and commercial operations" },
            { name: "Duke",          title: "Store Manager",                     reportsTo: "Director of Sales", focus: "Store operations and customer support" },
            { name: "Hollow",        title: "Director of Public Relations",      focus: "Communications, announcements and community image" },
            { name: "Shepard",       title: "Director of Public Safety",         focus: "Law enforcement, emergency services and public safety" },
            { name: "SJ",            title: "Director of Enterprise Operations", focus: "Businesses, enterprises and economic operations" },
            { name: "MooCowBurger",  title: "Director of Organizational Affairs", focus: "Gangs, cartels, markets and organizations" },
            { name: "Unknown",       title: "Director of Community Relations",   focus: "Recruitment, feedback and member concerns" }
        ]
    },

    socialMedia: {
        discord: {
            url: "https://discord.gg/vicebeachrp",
            enabled: true
        }
    },

    loadingMessages: [
        "Connecting to Vice Beach Roleplay...",
        "Loading custom assets...",
        "Synchronizing player data...",
        "Preparing the city...",
        "Loading emergency services...",
        "Loading civilian careers...",
        "Loading custom vehicles...",
        "Connecting to voice services...",
        "Loading server resources...",
        "Preparing your character...",
        "Finalizing connection...",
        "Welcome to Vice Beach Roleplay!"
    ],

    tips: [
        "Open the gang menu with /gangmenu to manage your crew.",
        "Use /drugmenu to see your drug operations and payout limits.",
        "Browse civilian careers any time with /careers.",
        "Hold more than one job? /jobs opens the multijob menu.",
        "Bosses: run your business from the /management console.",
        "Pay invoices from your phone, they are charged at the invoice amount.",
        "Check bins and dumpsters around the city, you may find something useful.",
        "Taxi and tow jobs pay fairly, but fares and payouts are capped.",
        "Paychecks pause after 30 minutes of standing still, keep moving.",
        "Want to join the LSPD? Apply at the clerk in the station.",
        "Drug labs only work while you are standing at the lab.",
        "Need help or want the full changelog? Join our Discord."
    ],

    music: {
        enabled: true,
        autoplay: true,
        volume: 0.1, // 0.0 to 1.0
        tracks: [
            {
                title: "Drunk and Nasty (feat. Sharc)",
                artist: "Pi'erre Bourne",
                url: "assets/music/music1.mp3"
            },
            {
                title: "42 Dugg - Maybach ft. Future",
                artist: "42 Dugg",
                url: "assets/music/music2.mp3"
            }
        ]
    },

    effects: {
        particles: {
            enabled: true,
            count: 28
        },
        backgroundVideo: {
            enabled: true,
            fallbackImage: "assets/background.jpg"
        },
        animations: {
            enabled: true
        }
    },

    updates: {
        maxShown: 3,
        rotateSeconds: 9
    },

    loading: {
        simulateProgress: true, // set to false to only use real FiveM loading events
        duration: 30000,        // milliseconds
        steps: [
            { progress: 10, message: "Connecting to server..." },
            { progress: 25, message: "Loading game assets..." },
            { progress: 40, message: "Synchronizing data..." },
            { progress: 60, message: "Loading world..." },
            { progress: 80, message: "Preparing character..." },
            { progress: 95, message: "Finalizing..." },
            { progress: 100, message: "Welcome!" }
        ]
    }
};

if (typeof module !== 'undefined' && module.exports) {
    module.exports = { LoadingScreenConfig };
}
