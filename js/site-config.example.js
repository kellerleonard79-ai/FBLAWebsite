// A made-up school, to show how another school could use this site.
// To try it, copy everything in this file into js/site-config.js.

const siteConfig = {
  schoolName: "Example High School",
  shortName: "EHS SGA",
  sgaName: "Student Government",

  // White text sits on main and dark, and main text sits on light, so each
  // pair needs at least 4.5 to 1 contrast.
  colors: {
    main: "#1f4e79",
    dark: "#163857",
    light: "#e9f0f7",
  },

  // Width and height are the real size of each file. They save the right
  // space, so the page does not jump when an image loads.
  images: {
    logo: {
      path: "/assets/images/example/logo.svg",
      description: "Example High School Student Government",
      width: 416,
      height: 102,
    },
    footerLogo: {
      path: "/assets/images/example/logo-white.svg",
      description: "Example High School Student Government",
      width: 416,
      height: 102,
    },
    crest: {
      path: "/assets/images/example/crest.svg",
      description: "Example High School crest",
      width: 104,
      height: 112,
    },
    banner: {
      path: "/assets/images/example/banner.svg",
      description: "Example High School Student Government",
      width: 1792,
      height: 281,
    },
    favicon: {
      path: "/assets/images/example/favicon.svg",
    },
  },
};
