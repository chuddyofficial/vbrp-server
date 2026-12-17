// GTA V atlas tiles on a Leaflet CRS.Simple map. Only the selected location is shown, with one pulsing pin.
const center_x = 117.3;
const center_y = 172.8;
const scale_x = 0.02072;
const scale_y = 0.0205;
var mymap = null;
var pinMarker = null;
let currentCoords = { x: -1, y: -1 };

const CUSTOM_CRS = L.extend({}, L.CRS.Simple, {
  projection: L.Projection.LonLat,
  scale: function (zoom) { return Math.pow(2, zoom); },
  zoom: function (sc) { return Math.log(sc) / 0.6931471805599453; },
  distance: function (pos1, pos2) {
    var x_difference = pos2.lng - pos1.lng;
    var y_difference = pos2.lat - pos1.lat;
    return Math.sqrt(x_difference * x_difference + y_difference * y_difference);
  },
  transformation: new L.Transformation(scale_x, center_x, -scale_y, center_y),
  infinite: true,
});

const AtlasStyle = L.tileLayer('mapStyles/styleAtlas/{z}/{x}/{y}.jpg', {
  minZoom: 5, maxZoom: 5, noWrap: true, continuousWorld: false, id: 'styleAtlas map',
});

const pinIcon = L.divIcon({ className: 'pin', html: '<span></span>', iconSize: [18, 18], iconAnchor: [9, 9] });

function createMap() {
  if (mymap) return;
  mymap = L.map('map', {
    crs: CUSTOM_CRS,
    minZoom: 5,
    maxZoom: 5,
    maxNativeZoom: 5,
    preferCanvas: true,
    layers: [AtlasStyle],
    center: [0, 0],
    zoom: 5,
    zoomControl: false,
    attributionControl: false,
    dragging: false,
    boxZoom: false,
    scrollWheelZoom: false,
    doubleClickZoom: false,
    keyboard: false,
    touchZoom: false,
  });
}

function closemap() {
  if (mymap) { mymap.remove(); }
  mymap = null;
  pinMarker = null;
  currentCoords = { x: -1, y: -1 };
}

// Centres the map on a world coordinate and moves the single pin there.
function goToCoords(x, y) {
  if (!mymap) return;
  mymap.invalidateSize();
  if (currentCoords.x === x && currentCoords.y === y) return;
  currentCoords = { x: x, y: y };
  mymap.setView([y, x], 5, { animate: false });
  if (pinMarker) {
    pinMarker.setLatLng([y, x]);
  } else {
    pinMarker = L.marker([y, x], { icon: pinIcon, interactive: false, keyboard: false }).addTo(mymap);
  }
}
