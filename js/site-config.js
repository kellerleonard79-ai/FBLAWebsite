// Everything that identifies our school. This is the only file to change when
// the name, colors, or images change. js/layout.js puts these on every page.

const siteConfig = {
  schoolName: "Pensacola High School",
  shortName: "PHS SGA",
  sgaName: "Student Government Association",

  // White text sits on main and dark, and main text sits on light, so each
  // pair needs at least 4.5 to 1 contrast.
  colors: {
    main: "#8e231c",
    dark: "#6f1a15",
    light: "#f7ebea",
  },

  // Width and height are the real size of each file. They save the right
  // space, so the page does not jump when an image loads.
  images: {
    logo: {
      path: "/assets/images/maroon-phs-sga-logo.png",
      description: "Pensacola High School Student Government Association",
      width: 416,
      height: 102,
    },
    footerLogo: {
      path: "/assets/images/white-phs-sga-logo.png",
      description: "Pensacola High School Student Government Association",
      width: 416,
      height: 102,
    },
    crest: {
      path: "/assets/images/crest.png",
      description: "Pensacola High School crest",
      width: 104,
      height: 112,
    },
    banner: {
      path: "/assets/images/masthead.png",
      description: "Pensacola High School Student Government Association",
      width: 1792,
      height: 281,
    },
    favicon: {
      path: "/assets/images/favicon.png",
    },
  },
};
