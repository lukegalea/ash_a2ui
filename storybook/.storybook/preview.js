import "../../priv/js/ash_a2ui_theme.css";
import "./preview.css";

import {createPreview} from "../support/preview.js";

export default createPreview({
  themes: [
    {value: "light", title: "Light", attributes: {class: "a2ui-light"}},
    {value: "dark", title: "Dark", attributes: {class: "a2ui-dark"}},
  ],
});
