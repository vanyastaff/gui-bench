//! The dashboard of `apps/shared/dashboard.rs` in FLUI: the `app` scenario (sidebar, top bar,
//! metric cards, chart with filters, orders, message feed) and the `list` scenario (the orders in
//! FLUI's virtual `ListView`).
//!
//! Every position, size, color, text and data row comes from the shared spec (`crate::spec`):
//! orders from `spec::order`, `spec::arranged` and `spec::visible`, the list rows from
//! `spec::list_order`, messages from `spec::message`, metric values from `spec::kpi_value` on a
//! `spec::LIVE_INTERVAL_MS` tick and chart bars from `spec::bar_height` and
//! `spec::previous_height`. Blocks sit in `Stack`s at the spec's offsets, so the page does not
//! depend on how the widgets size themselves; the widgets that do keep their own look (the
//! Material `Switch`, `Checkbox` and `TextField`) are placed at the spec's size.
//!
//! State follows FLUI's idiom: signals are created in `create_state`, an order row is keyed by its
//! number and holds its own hover, and a metric card reads the tick itself, so a tick rebuilds the
//! cards alone.

use std::cell::RefCell;
use std::rc::Rc;
use std::time::Duration;

use flui::animation::curves;
use flui::foundation::ValueKey;
use flui::geometry::{Angle, Offset, Radius};
use flui::material::{Checkbox, InputDecoration};
use flui::painting::BoxFit;
use flui::painting::styling::{
    Border, BorderRadius, BorderRadiusExt, BorderSide, BorderStyle, BoxDecoration, BoxShadow, Color,
};
use flui::painting::typography::{FontWeight, TextStyle};
use flui::prelude::*;
use flui::scheduler::{AsyncDriver, TaskToken};
use flui::view::WriterSource;
use flui::widgets::{AnimatedRotation, ClipRect, FittedBox};

use crate::cli::Scenario;
use crate::spec::{self, Status};

// ---- Geometry -------------------------------------------------------------------------------

const SIDEBAR_WIDTH: f64 = spec::SIDEBAR_WIDTH as f64;
const TOPBAR_HEIGHT: f64 = spec::TOPBAR_HEIGHT as f64;
const ORDER_ROW_HEIGHT: f64 = spec::ORDER_ROW_HEIGHT as f64;
const TABLE_HEADER_HEIGHT: f64 = spec::TABLE_HEADER_HEIGHT as f64;
/// The left of the content area in the window.
const CONTENT_LEFT: f64 = (spec::SIDEBAR_WIDTH + spec::CONTENT_PADDING) as f64;
/// The top of the chart and filter row in the window.
const ROW2_TOP: f64 =
    (spec::TOPBAR_HEIGHT + spec::CONTENT_PADDING + spec::KPI_HEIGHT + spec::GAP) as f64;
/// The left of the filter card in the window.
const FILTERS_LEFT: f64 = CONTENT_LEFT + (spec::CHART_WIDTH + spec::GAP) as f64;
/// Where the amount column ends, from the right edge of the orders.
const AMOUNT_RIGHT: f64 =
    (spec::WINDOW.0 - spec::SIDEBAR_WIDTH - 2.0 * spec::CONTENT_PADDING - spec::COL_AMOUNT_END)
        as f64;
/// The degrees the spinner turns in one live tick.
const LIVE_STEP: f64 = 360.0 * spec::LIVE_INTERVAL_MS as f64 / spec::SPINNER_PERIOD_MS as f64;
const LIVE_TICK: Duration = Duration::from_millis(spec::LIVE_INTERVAL_MS);

fn px(value: f32) -> f64 {
    f64::from(value)
}

fn rgb(hex: u32) -> Color {
    Color::rgb((hex >> 16) as u8, (hex >> 8) as u8, hex as u8)
}

fn shadow(shadow: spec::Shadow) -> BoxShadow {
    let [red, green, blue] = [16, 8, 0].map(|shift| (shadow.color >> shift) as u8);
    BoxShadow::new(
        Color::rgba(red, green, blue, (shadow.alpha * 255.0).round() as u8),
        Offset::new(px(shadow.x), px(shadow.y)),
        px(shadow.blur),
        0.0,
    )
}

fn text(label: impl Into<String>, size: f32, color: u32, weight: FontWeight) -> Text {
    Text::new(label.into()).style(
        TextStyle::new()
            .with_font_size(px(size))
            .with_font_weight(weight)
            .with_color(rgb(color)),
    )
}

fn plain(label: impl Into<String>, size: f32, color: u32) -> Text {
    text(label, size, color, FontWeight::W400)
}

/// Semibold text, weight 600.
fn semibold(label: impl Into<String>, size: f32, color: u32) -> Text {
    text(label, size, color, FontWeight::W600)
}

/// A box of `color` and `radius`, `width` by `height`.
fn swatch(width: f64, height: f64, color: u32, radius: f64) -> BoxedView {
    Container::new()
        .width(width)
        .height(height)
        .decoration(
            BoxDecoration::with_color(rgb(color))
                .set_border_radius(Some(BorderRadius::circular(radius))),
        )
        .boxed()
}

/// A child placed at `left`, `top` of the stack it is in.
fn at(left: f64, top: f64, child: impl IntoView) -> BoxedView {
    Positioned::new(child).left(left).top(top).boxed()
}

/// A child of `width` by `height` at `left`, `top`.
fn placed(left: f64, top: f64, width: f64, height: f64, child: impl IntoView) -> BoxedView {
    Positioned::new(child)
        .left(left)
        .top(top)
        .width(width)
        .height(height)
        .boxed()
}

/// A child pinned to the four edges of its stack, so it follows the window.
fn edges(left: f64, top: f64, right: f64, bottom: f64, child: impl IntoView) -> BoxedView {
    Positioned::new(child)
        .left(left)
        .top(top)
        .right(right)
        .bottom(bottom)
        .boxed()
}

/// A text of height `height` centred on its box, placed at `left`, `top`.
fn centered_text(left: f64, top: f64, height: f64, label: Text) -> BoxedView {
    Positioned::new(Align::new(Alignment::CENTER_LEFT).child(label))
        .left(left)
        .top(top)
        .height(height)
        .boxed()
}

/// A 1 px line over the full width of its stack, `bottom` px above the stack's bottom edge.
fn rule(color: u32, bottom: f64) -> BoxedView {
    Positioned::new(ColoredBox::new(rgb(color)))
        .left(0.0)
        .right(0.0)
        .bottom(bottom)
        .height(1.0)
        .boxed()
}

/// The card look: white, radius `CARD_RADIUS`, the card shadow.
fn card_decoration() -> BoxDecoration {
    BoxDecoration::with_color(rgb(spec::CARD_BG))
        .set_border_radius(Some(BorderRadius::circular(px(spec::CARD_RADIUS))))
        .set_box_shadow(Some(vec![shadow(spec::SHADOW_CARD)]))
}

/// A card of `height` over the width it is given, holding the `children` of a stack.
fn card(height: f64, children: Vec<BoxedView>) -> BoxedView {
    Container::new()
        .height(height)
        .decoration(card_decoration())
        .child(Stack::new(children))
        .boxed()
}

/// A filled pill of `height` with `padding` on both sides that wraps `label`.
fn pill(height: f64, padding: f64, background: Color, label: Text) -> BoxedView {
    Container::new()
        .height(height)
        .padding(EdgeInsets::symmetric(0.0, padding))
        .alignment(Alignment::CENTER)
        .decoration(
            BoxDecoration::with_color(background)
                .set_border_radius(Some(BorderRadius::circular(height / 2.0))),
        )
        .child(label)
        .boxed()
}

/// A circle of `size` with `initials`.
fn avatar(size: f32, color: u32, initials: &str, font: f32) -> BoxedView {
    Container::new()
        .width(px(size))
        .height(px(size))
        .alignment(Alignment::CENTER)
        .decoration(
            BoxDecoration::with_color(rgb(color))
                .set_border_radius(Some(BorderRadius::circular(px(size) / 2.0))),
        )
        .child(semibold(initials, font, spec::PRIMARY_TEXT))
        .boxed()
}

/// The Material switch is 52x32 whatever its constraints: it is scaled to the width of the box it
/// is placed in, the spec's 40x22.
fn scaled_switch(switch: Switch) -> BoxedView {
    FittedBox::new().fit(BoxFit::FitWidth).child(switch).boxed()
}

/// A button of the top bar and the filters: a label on a filled or outlined box.
fn button(label: &str, primary: bool) -> BoxedView {
    let decoration = if primary {
        BoxDecoration::with_color(rgb(spec::PRIMARY))
            .set_border_radius(Some(BorderRadius::circular(8.0)))
            .set_box_shadow(Some(vec![shadow(spec::SHADOW_SMALL)]))
    } else {
        BoxDecoration::with_color(rgb(spec::SECONDARY_BG))
            .set_border_radius(Some(BorderRadius::circular(8.0)))
            .set_border(Some(Border::all(BorderSide::new(
                rgb(spec::SECONDARY_BORDER),
                1.0,
                BorderStyle::Solid,
            ))))
    };
    let ink = if primary {
        spec::PRIMARY_TEXT
    } else {
        spec::TEXT
    };
    Container::new()
        .alignment(Alignment::CENTER)
        .decoration(decoration)
        .child(semibold(label, spec::FONT_SIZE, ink))
        .boxed()
}

// ---- State ----------------------------------------------------------------------------------

/// The statuses the orders show, one bit for every row of `Status::ALL`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Shown(u8);

impl Shown {
    const EVERY: Self = Self(0b1111);

    fn bit(status: Status) -> u8 {
        1 << status.filter_row()
    }

    fn shows(self, status: Status) -> bool {
        self.0 & Self::bit(status) != 0
    }

    fn toggled(self, status: Status) -> Self {
        Self(self.0 ^ Self::bit(status))
    }

    /// The flags `spec::visible` takes.
    fn flags(self) -> [bool; 4] {
        Status::ALL.map(|status| self.shows(status))
    }
}

/// The orders of a table of `rows` that the filter and the search leave, in the chosen order.
fn visible_orders(rows: usize, shown: Shown, query: &str, sorted: bool) -> Vec<spec::Order> {
    let flags = shown.flags();
    let orders = spec::orders(rows)
        .into_iter()
        .filter(|order| spec::visible(order, &flags, query))
        .collect();
    spec::arranged(orders, sorted)
}

/// What the "live" switch starts and stops: a task that counts ticks.
#[derive(Clone)]
struct LiveTicker {
    ticks: Signal<u64>,
    writer: WriterSource,
    driver: Option<AsyncDriver>,
    task: Rc<RefCell<Option<TaskToken>>>,
}

impl LiveTicker {
    /// Starts ticking when `on` and stops when not. A switch turned on twice keeps one task: the
    /// new one replaces the old.
    fn switch(&self, on: bool) {
        let started = on.then(|| self.start()).flatten();
        // Taken out of the cell before it drops: the task's destructor drops its captures, and
        // the cell is free while it does.
        let stopped = self.task.replace(started);
        drop(stopped);
    }

    fn start(&self) -> Option<TaskToken> {
        let driver = self.driver.as_ref()?;
        let timer = driver.timer();
        let (ticks, writer) = (self.ticks, self.writer.clone());
        Some(driver.spawn_local(Box::pin(async move {
            loop {
                timer.sleep(LIVE_TICK).await;
                // Refused once the page's UI runtime has gone: the task ends.
                if writer
                    .write(|ctx| ticks.update(ctx, |ticks| *ticks += 1))
                    .is_err()
                {
                    return;
                }
            }
        })))
    }
}

// ---- The page -------------------------------------------------------------------------------

/// The `app` and `list` scenarios.
#[derive(Clone, StatelessView)]
pub struct BenchApp {
    scenario: Scenario,
}

impl BenchApp {
    /// The page the arguments named.
    pub fn new(scenario: Scenario) -> Self {
        Self { scenario }
    }
}

impl StatelessView for BenchApp {
    fn build(&self, _ctx: &dyn BuildContext) -> impl IntoView {
        let scenario = self.scenario;
        MaterialApp::router(Router::new(
            BenchRoute::Page,
            move |_route: &BenchRoute, _ctx| BenchPage { scenario }.boxed(),
        ))
    }
}

#[derive(Routable, Clone, Debug, PartialEq)]
enum BenchRoute {
    #[route("/")]
    Page,
}

#[derive(Clone, StatefulView)]
struct BenchPage {
    scenario: Scenario,
}

struct BenchPageState {
    rows: usize,
    messages: Rc<[spec::Message]>,
    nav_active: Signal<usize>,
    nav_hover: Signal<Option<usize>>,
    compare: Signal<bool>,
    segment: Signal<usize>,
    shown: Signal<Shown>,
    sorted: Signal<bool>,
    search: Signal<String>,
    menu_open: Signal<bool>,
    live: Signal<bool>,
    ticks: Signal<u64>,
    search_field: TextEditingController,
    ticking: LiveTicker,
}

impl StatefulView for BenchPage {
    type State = BenchPageState;

    fn create_state(&self, ctx: &dyn LifecycleContext) -> Self::State {
        let (rows, messages) = match self.scenario {
            Scenario::App { count } => (count, spec::messages(count).into()),
            Scenario::List { count } => (count, Rc::default()),
        };
        let ticks = ctx.signal(0);
        BenchPageState {
            rows,
            messages,
            nav_active: ctx.signal(0),
            nav_hover: ctx.signal(None),
            compare: ctx.signal(false),
            segment: ctx.signal(0),
            shown: ctx.signal(Shown::EVERY),
            sorted: ctx.signal(false),
            search: ctx.signal(String::new()),
            menu_open: ctx.signal(false),
            live: ctx.signal(false),
            ticks,
            search_field: TextEditingController::new(),
            ticking: LiveTicker {
                ticks,
                writer: ctx.writer_source(),
                driver: ctx.async_driver(),
                task: Rc::default(),
            },
        }
    }
}

impl ViewState<BenchPage> for BenchPageState {
    fn build(&self, view: &BenchPage, ctx: &dyn BuildContext) -> impl IntoView {
        let body = match view.scenario {
            Scenario::App { .. } => self.app(ctx),
            Scenario::List { .. } => self.list(ctx),
        };
        Scaffold::new().body(Stack::new(body))
    }
}

impl BenchPageState {
    /// The children of the `app` window, in paint order.
    fn app(&self, ctx: &dyn BuildContext) -> Vec<BoxedView> {
        let active = self.nav_active.get(ctx);
        let mut children = vec![
            edges(
                SIDEBAR_WIDTH,
                TOPBAR_HEIGHT,
                0.0,
                0.0,
                Container::new()
                    .color(rgb(spec::PAGE_BG))
                    .child(match spec::page(active) {
                        spec::Page::Overview => self.overview(),
                        spec::Page::Messages => self.messages_page(),
                        spec::Page::Empty => empty_page(),
                    }),
            ),
            Positioned::new(self.sidebar(ctx))
                .left(0.0)
                .top(0.0)
                .bottom(0.0)
                .width(SIDEBAR_WIDTH)
                .boxed(),
            Positioned::new(self.top_bar(ctx, active))
                .left(SIDEBAR_WIDTH)
                .top(0.0)
                .right(0.0)
                .height(TOPBAR_HEIGHT)
                .boxed(),
        ];
        if self.menu_open.get(ctx) {
            children.push(self.export_menu());
        }
        children
    }

    fn sidebar(&self, ctx: &dyn BuildContext) -> BoxedView {
        let active = self.nav_active.get(ctx);
        let hovered = self.nav_hover.get(ctx);
        let mut children = vec![
            at(
                20.0,
                18.0,
                swatch(
                    px(spec::LOGO_SIZE),
                    px(spec::LOGO_SIZE),
                    spec::LOGO,
                    px(spec::LOGO_RADIUS),
                ),
            ),
            centered_text(
                60.0,
                0.0,
                TOPBAR_HEIGHT,
                semibold(spec::APP_NAME, spec::TITLE_FONT, spec::PRIMARY_TEXT),
            ),
        ];
        for (index, label) in spec::NAV_ITEMS.iter().enumerate() {
            children.push(self.nav_item(index, label, active, hovered));
        }
        children.extend([
            placed(
                0.0,
                px(spec::USER_RULE_Y),
                SIDEBAR_WIDTH,
                1.0,
                ColoredBox::new(rgb(spec::SIDEBAR_RULE)),
            ),
            at(
                20.0,
                740.0,
                avatar(
                    spec::USER_AVATAR,
                    spec::USER_COLOR,
                    spec::USER_INITIALS,
                    12.0,
                ),
            ),
            at(
                64.0,
                740.0,
                semibold(spec::USER_NAME, spec::FONT_SIZE, spec::PRIMARY_TEXT),
            ),
            at(
                64.0,
                758.0,
                plain(spec::USER_ROLE, 12.0, spec::SIDEBAR_MUTED),
            ),
        ]);
        Container::new()
            .color(rgb(spec::SIDEBAR_BG))
            .child(Stack::new(children))
            .boxed()
    }

    fn nav_item(
        &self,
        index: usize,
        label: &'static str,
        active: usize,
        hovered: Option<usize>,
    ) -> BoxedView {
        let background = if index == active {
            Some(spec::NAV_ACTIVE)
        } else if hovered == Some(index) {
            Some(spec::NAV_HOVER)
        } else {
            None
        };
        let icon = if index == active {
            spec::NAV_ICON_ACTIVE
        } else {
            spec::NAV_ICON_COLOR
        };
        let icon_size = px(spec::NAV_ICON);
        let mut inside = vec![
            at(
                16.0,
                (px(spec::NAV_HEIGHT) - icon_size) / 2.0,
                swatch(icon_size, icon_size, icon, 4.0),
            ),
            centered_text(
                44.0,
                0.0,
                px(spec::NAV_HEIGHT),
                plain(label, spec::FONT_SIZE, spec::SIDEBAR_TEXT),
            ),
        ];
        if index == spec::BADGE_ITEM {
            inside.push(
                Positioned::new(pill(
                    20.0,
                    7.0,
                    rgb(spec::BADGE_BG),
                    semibold(spec::BADGE_COUNT.to_string(), 12.0, spec::PRIMARY_TEXT),
                ))
                .right(12.0)
                .top(10.0)
                .boxed(),
            );
        }
        let (select, enter, leave) = (self.nav_active, self.nav_hover, self.nav_hover);
        placed(
            px(spec::NAV_X),
            px(spec::NAV_TOP) + px(spec::NAV_STRIDE) * index as f64,
            px(spec::NAV_WIDTH),
            px(spec::NAV_HEIGHT),
            MouseRegion::new()
                .on_enter(move |ctx, _source, _at| enter.set(ctx, Some(index)))
                .on_exit(move |ctx, _source, _at| {
                    let _gone = leave.update(ctx, |hovered| {
                        if *hovered == Some(index) {
                            *hovered = None;
                        }
                    });
                })
                .child(
                    GestureDetector::new()
                        .on_tap(move |ctx| select.set(ctx, index))
                        .child(
                            Container::new()
                                .decoration(
                                    BoxDecoration::with_color(
                                        background.map_or(Color::rgba(0, 0, 0, 0), rgb),
                                    )
                                    .set_border_radius(Some(
                                        BorderRadius::circular(px(spec::NAV_RADIUS)),
                                    )),
                                )
                                .child(Stack::new(inside)),
                        ),
                ),
        )
    }

    fn top_bar(&self, ctx: &dyn BuildContext, active: usize) -> BoxedView {
        let live = self.live.get(ctx);
        let (live_signal, ticking, ticks) = (self.live, self.ticking.clone(), self.ticks);
        let search = self.search;
        let menu = self.menu_open;
        let mut children = vec![
            rule(spec::RULE, 0.0),
            centered_text(
                px(spec::TOPBAR_TITLE_X) - SIDEBAR_WIDTH,
                0.0,
                TOPBAR_HEIGHT,
                semibold(
                    spec::NAV_ITEMS[active.min(spec::NAV_ITEMS.len() - 1)],
                    spec::TITLE_FONT + 4.0,
                    spec::TEXT,
                ),
            ),
            placed(
                px(spec::SEARCH_X) - SIDEBAR_WIDTH,
                14.0,
                px(spec::SEARCH_WIDTH),
                px(spec::CONTROL_HEIGHT),
                Container::new()
                    .decoration(
                        BoxDecoration::with_color(rgb(spec::INPUT_BG))
                            .set_border_radius(Some(BorderRadius::circular(8.0)))
                            .set_border(Some(Border::all(BorderSide::new(
                                rgb(spec::INPUT_BORDER),
                                1.0,
                                BorderStyle::Solid,
                            )))),
                    )
                    // The Material field paints its underline below the box: it is cut off.
                    .child(
                        ClipRect::new().child(
                            TextField::new(self.search_field.clone())
                                .decoration(InputDecoration {
                                    hint_text: Some(spec::SEARCH_PLACEHOLDER.to_owned()),
                                    ..InputDecoration::default()
                                })
                                .on_changed(move |ctx, text| search.set(ctx, text.to_owned())),
                        ),
                    ),
            ),
            placed(
                px(spec::LIVE_X) - SIDEBAR_WIDTH,
                px(spec::LIVE_Y),
                px(spec::SWITCH_WIDTH),
                px(spec::SWITCH_HEIGHT),
                scaled_switch(Switch::new(live).on_changed(move |ctx, on| {
                    ticking.switch(on);
                    let _gone = live_signal.set(ctx, on);
                    if !on {
                        let _gone = ticks.set(ctx, 0);
                    }
                })),
            ),
            placed(
                px(spec::EXPORT_X) - SIDEBAR_WIDTH,
                14.0,
                px(spec::EXPORT_WIDTH),
                px(spec::CONTROL_HEIGHT),
                GestureDetector::new()
                    .on_tap(move |ctx| menu.update(ctx, |open| *open = !*open))
                    .child(button(spec::EXPORT_LABEL, true)),
            ),
            at(
                px(spec::TOPBAR_AVATAR_X) - SIDEBAR_WIDTH,
                14.0,
                avatar(36.0, spec::USER_COLOR, spec::USER_INITIALS, 13.0),
            ),
        ];
        if live {
            let turned = Angle::from_degrees(self.ticks.get(ctx) as f64 * LIVE_STEP);
            let size = px(spec::SPINNER_SIZE);
            children.push(at(
                px(spec::SPINNER_X) - SIDEBAR_WIDTH,
                32.0 - size / 2.0,
                AnimatedRotation::new(turned)
                    .duration(LIVE_TICK)
                    .curve(curves::LINEAR)
                    .child(swatch(size, size, spec::PRIMARY, px(spec::SPINNER_RADIUS))),
            ));
        }
        Container::new()
            .color(rgb(spec::TOPBAR_BG))
            .child(Stack::new(children))
            .boxed()
    }

    fn export_menu(&self) -> BoxedView {
        let close = self.menu_open;
        let items = spec::MENU_ITEMS
            .into_iter()
            .map(|label| {
                GestureDetector::new()
                    .on_tap(move |ctx| close.set(ctx, false))
                    .child(MenuItem { label })
                    .boxed()
            })
            .collect::<Vec<BoxedView>>();
        let height = 2.0 * px(spec::MENU_PADDING) + px(spec::MENU_ITEM_HEIGHT) * items.len() as f64;
        placed(
            px(spec::MENU_X),
            px(spec::MENU_Y),
            px(spec::MENU_WIDTH),
            height,
            Container::new()
                .padding(EdgeInsets::all(px(spec::MENU_PADDING)))
                .decoration(
                    BoxDecoration::with_color(rgb(spec::CARD_BG))
                        .set_border_radius(Some(BorderRadius::circular(8.0)))
                        .set_border(Some(Border::all(BorderSide::new(
                            rgb(spec::RULE),
                            1.0,
                            BorderStyle::Solid,
                        ))))
                        .set_box_shadow(Some(vec![shadow(spec::SHADOW_CARD)])),
                )
                .child(Column::new(items)),
        )
    }

    fn overview(&self) -> BoxedView {
        SingleChildScrollView::new()
            .child(
                Padding::all(px(spec::CONTENT_PADDING)).child(
                    Column::new((
                        MetricCards { ticks: self.ticks },
                        Chart {
                            compare: self.compare,
                            segment: self.segment,
                            shown: self.shown,
                            search: self.search,
                            search_field: self.search_field.clone(),
                        },
                        OrdersCard {
                            rows: self.rows,
                            shown: self.shown,
                            sorted: self.sorted,
                            search: self.search,
                        },
                    ))
                    .cross_axis_alignment(CrossAxisAlignment::Stretch)
                    .spacing(px(spec::GAP)),
                ),
            )
            .boxed()
    }

    fn messages_page(&self) -> BoxedView {
        let cards = self
            .messages
            .iter()
            .enumerate()
            .map(|(index, message)| {
                MessageCard {
                    key: ValueKey::new(index as u32),
                    message: message.clone(),
                }
                .boxed()
            })
            .collect::<Vec<BoxedView>>();
        SingleChildScrollView::new()
            .child(
                Padding::all(px(spec::CONTENT_PADDING)).child(
                    Column::new(cards)
                        .cross_axis_alignment(CrossAxisAlignment::Stretch)
                        .spacing(px(spec::MESSAGE_GAP)),
                ),
            )
            .boxed()
    }

    /// The children of the `list` window: the header over the virtual list.
    fn list(&self, ctx: &dyn BuildContext) -> Vec<BoxedView> {
        let sorted = self.sorted.get(ctx);
        let sort = self.sorted;
        let rows = self.rows;
        // The rows by amount are computed once per build of a sorted list, not per row.
        let by_amount: Option<Rc<[u32]>> = sorted.then(|| spec::list_order(rows, true).into());
        let list = ListView::builder(rows, ORDER_ROW_HEIGHT, move |row| {
            let index = by_amount.as_ref().map_or(row, |ids| ids[row] as usize);
            let order = spec::order(index);
            Some(
                OrderRow {
                    key: ValueKey::new(order.number),
                    order,
                }
                .boxed(),
            )
        });
        vec![
            edges(
                0.0,
                TABLE_HEADER_HEIGHT,
                0.0,
                0.0,
                Container::new().color(rgb(spec::CARD_BG)).child(list),
            ),
            Positioned::new(table_header(sort, sorted, false))
                .left(0.0)
                .top(0.0)
                .right(0.0)
                .height(TABLE_HEADER_HEIGHT)
                .boxed(),
        ]
    }
}

fn empty_page() -> BoxedView {
    Align::new(Alignment::TOP_CENTER)
        .child(
            Padding::only(0.0, px(spec::EMPTY_TOP), 0.0, 0.0).child(plain(
                spec::EMPTY_LABEL,
                spec::FONT_SIZE,
                spec::MUTED,
            )),
        )
        .boxed()
}

#[derive(Clone, StatelessView)]
struct MenuItem {
    label: &'static str,
}

impl StatelessView for MenuItem {
    fn build(&self, _ctx: &dyn BuildContext) -> impl IntoView {
        HoverBox {
            height: px(spec::MENU_ITEM_HEIGHT),
            label: plain(self.label, spec::FONT_SIZE, spec::TEXT),
        }
    }
}

/// A menu item: a box that takes `MENU_HOVER` under the pointer, its label 12 from the left.
#[derive(Clone, StatefulView)]
struct HoverBox {
    height: f64,
    label: Text,
}

struct HoverBoxState {
    hovered: Signal<bool>,
}

impl StatefulView for HoverBox {
    type State = HoverBoxState;

    fn create_state(&self, ctx: &dyn LifecycleContext) -> Self::State {
        HoverBoxState {
            hovered: ctx.signal(false),
        }
    }
}

impl ViewState<HoverBox> for HoverBoxState {
    fn build(&self, view: &HoverBox, ctx: &dyn BuildContext) -> impl IntoView {
        let hovered = self.hovered.get(ctx);
        let (enter, leave) = (self.hovered, self.hovered);
        MouseRegion::new()
            .on_enter(move |ctx, _source, _at| enter.set(ctx, true))
            .on_exit(move |ctx, _source, _at| leave.set(ctx, false))
            .child(
                Container::new()
                    .height(view.height)
                    .padding(EdgeInsets::symmetric(0.0, 12.0))
                    .alignment(Alignment::CENTER_LEFT)
                    .decoration(
                        BoxDecoration::with_color(rgb(if hovered {
                            spec::MENU_HOVER
                        } else {
                            spec::CARD_BG
                        }))
                        .set_border_radius(Some(BorderRadius::circular(6.0))),
                    )
                    .child(view.label.clone()),
            )
    }
}

/// The four metric cards, which read the tick themselves; equal cards skip a rebuild of the page
/// around them (ADR-0412).
#[derive(Clone, PartialEq, StatelessView)]
struct MetricCards {
    ticks: Signal<u64>,
}

impl StatelessView for MetricCards {
    fn build(&self, ctx: &dyn BuildContext) -> impl IntoView {
        let tick = self.ticks.get(ctx);
        let cards = spec::KPIS
            .iter()
            .enumerate()
            .map(|(index, kpi)| {
                let (background, ink) = if kpi.up {
                    (spec::UP_BG, spec::UP_TEXT)
                } else {
                    (spec::DOWN_BG, spec::DOWN_TEXT)
                };
                let mut inside = vec![
                    at(20.0, 18.0, plain(kpi.label, 13.0, spec::MUTED)),
                    at(
                        20.0,
                        40.0,
                        text(
                            spec::kpi_value(index, tick),
                            24.0,
                            spec::TEXT,
                            FontWeight::W700,
                        ),
                    ),
                    at(
                        20.0,
                        78.0,
                        pill(22.0, 8.0, rgb(background), semibold(kpi.delta, 12.0, ink)),
                    ),
                ];
                // The bars end 20 px inside the card and stand on its y 92, whatever its width.
                for (bar, height) in kpi.spark.iter().enumerate() {
                    let from_right =
                        20.0 + px(spec::SPARK_STEP) * (spec::SPARK_BARS - 1 - bar) as f64;
                    inside.push(
                        Positioned::new(swatch(
                            px(spec::SPARK_BAR_WIDTH),
                            px(*height),
                            spec::SPARK,
                            2.0,
                        ))
                        .right(from_right)
                        .bottom(px(spec::KPI_HEIGHT) - 92.0)
                        .boxed(),
                    );
                }
                Expanded::new(card(px(spec::KPI_HEIGHT), inside)).boxed()
            })
            .collect::<Vec<BoxedView>>();
        Row::new(cards).spacing(px(spec::GAP))
    }
}

/// The chart card and the filter card beside it.
#[derive(Clone, StatelessView)]
struct Chart {
    compare: Signal<bool>,
    segment: Signal<usize>,
    shown: Signal<Shown>,
    search: Signal<String>,
    search_field: TextEditingController,
}

impl StatelessView for Chart {
    fn build(&self, ctx: &dyn BuildContext) -> impl IntoView {
        let compare = self.compare.get(ctx);
        let segment = self.segment.get(ctx);
        let plot_left = px(spec::PLOT_X) - CONTENT_LEFT;
        let baseline = px(spec::PLOT_BOTTOM) - ROW2_TOP;
        let mut inside = vec![at(
            20.0,
            20.0,
            semibold(spec::CHART_TITLE, spec::TITLE_FONT, spec::TEXT),
        )];
        let track = 2.0 * 2.0 + px(spec::SEGMENT_WIDTH) * spec::SEGMENTS.len() as f64;
        inside.push(placed(
            px(spec::CHART_WIDTH) - 20.0 - track,
            16.0,
            track,
            px(spec::SEGMENT_HEIGHT) + 4.0,
            Container::new()
                .padding(EdgeInsets::all(2.0))
                .decoration(
                    BoxDecoration::with_color(rgb(spec::SEGMENT_TRACK))
                        .set_border_radius(Some(BorderRadius::circular(8.0))),
                )
                .child(Row::new(
                    spec::SEGMENTS
                        .into_iter()
                        .enumerate()
                        .map(|(index, label)| {
                            let select = self.segment;
                            let selected = index == segment;
                            let mut decoration = BoxDecoration::with_color(rgb(if selected {
                                spec::CARD_BG
                            } else {
                                spec::SEGMENT_TRACK
                            }))
                            .set_border_radius(Some(BorderRadius::circular(6.0)));
                            if selected {
                                decoration = decoration
                                    .set_box_shadow(Some(vec![shadow(spec::SHADOW_SMALL)]));
                            }
                            GestureDetector::new()
                                .on_tap(move |ctx| select.set(ctx, index))
                                .child(
                                    Container::new()
                                        .width(px(spec::SEGMENT_WIDTH))
                                        .height(px(spec::SEGMENT_HEIGHT))
                                        .alignment(Alignment::CENTER)
                                        .decoration(decoration)
                                        .child(semibold(
                                            label,
                                            13.0,
                                            if selected { spec::TEXT } else { spec::MUTED },
                                        )),
                                )
                                .boxed()
                        })
                        .collect::<Vec<BoxedView>>(),
                )),
        ));
        for line in spec::GRID_LINES {
            inside.push(placed(
                plot_left,
                px(line) - ROW2_TOP,
                px(spec::CHART_SLOT) * spec::CHART_BARS as f64,
                1.0,
                ColoredBox::new(rgb(spec::GRID)),
            ));
        }
        for slot in 0..spec::CHART_BARS {
            let x = plot_left + px(spec::CHART_SLOT) * slot as f64;
            if compare {
                let previous = px(spec::previous_height(segment, slot));
                let current = px(spec::bar_height(segment, slot));
                inside.push(at(
                    x + 3.0,
                    baseline - previous,
                    swatch(8.0, previous, spec::BAR_PREVIOUS, 4.0),
                ));
                inside.push(at(
                    x + 13.0,
                    baseline - current,
                    swatch(8.0, current, spec::BAR, 4.0),
                ));
            } else {
                let height = px(spec::bar_height(segment, slot));
                inside.push(at(
                    x + 4.0,
                    baseline - height,
                    swatch(17.0, height, spec::BAR, 4.0),
                ));
            }
        }
        Row::new((
            Expanded::new(card(px(spec::ROW2_HEIGHT), inside)),
            SizedBox::width(px(spec::FILTERS_WIDTH)).child(Filters {
                compare: self.compare,
                segment: self.segment,
                shown: self.shown,
                search: self.search,
                search_field: self.search_field.clone(),
            }),
        ))
        .cross_axis_alignment(CrossAxisAlignment::Start)
        .spacing(px(spec::GAP))
    }
}

/// The filter card: the status checkboxes, the compare switch, Reset and Apply.
#[derive(Clone, StatelessView)]
struct Filters {
    compare: Signal<bool>,
    segment: Signal<usize>,
    shown: Signal<Shown>,
    search: Signal<String>,
    search_field: TextEditingController,
}

impl StatelessView for Filters {
    fn build(&self, ctx: &dyn BuildContext) -> impl IntoView {
        let shown = self.shown.get(ctx);
        let compare = self.compare.get(ctx);
        let box_left = px(spec::CHECK_X) - FILTERS_LEFT;
        let mut inside = vec![at(
            20.0,
            20.0,
            semibold(spec::FILTERS_TITLE, spec::TITLE_FONT, spec::TEXT),
        )];
        for (row, status) in Status::ALL.into_iter().enumerate() {
            let top = px(spec::CHECK_TOP) - ROW2_TOP + px(spec::CHECK_STRIDE) * row as f64;
            let signal = self.shown;
            inside.push(placed(
                box_left,
                top + (px(spec::CHECK_STRIDE) - px(spec::CHECK_SIZE)) / 2.0,
                px(spec::CHECK_SIZE),
                px(spec::CHECK_SIZE),
                Checkbox::new(shown.shows(status))
                    .on_changed(move |ctx, _on| signal.update(ctx, |s| *s = s.toggled(status))),
            ));
            inside.push(centered_text(
                box_left + 28.0,
                top,
                px(spec::CHECK_STRIDE),
                plain(status.label(), spec::FONT_SIZE, spec::TEXT),
            ));
        }
        let toggle = self.compare;
        inside.push(centered_text(
            box_left,
            px(spec::COMPARE_Y) - ROW2_TOP,
            28.0,
            plain(spec::COMPARE_LABEL, spec::FONT_SIZE, spec::TEXT),
        ));
        inside.push(placed(
            px(spec::SWITCH_X) - FILTERS_LEFT,
            px(spec::SWITCH_Y) - ROW2_TOP,
            px(spec::SWITCH_WIDTH),
            px(spec::SWITCH_HEIGHT),
            scaled_switch(Switch::new(compare).on_changed(move |ctx, on| toggle.set(ctx, on))),
        ));
        let (reset_shown, reset_compare, reset_segment) = (self.shown, self.compare, self.segment);
        let (reset_search, reset_field) = (self.search, self.search_field.clone());
        inside.push(placed(
            px(spec::RESET_X) - FILTERS_LEFT,
            px(spec::BUTTONS_Y) - ROW2_TOP,
            px(spec::BUTTON_WIDTH),
            px(spec::CONTROL_HEIGHT),
            GestureDetector::new()
                .on_tap(move |ctx| {
                    // Refused only once the page's runtime has gone.
                    let _gone = reset_shown.set(ctx, Shown::EVERY);
                    let _gone = reset_compare.set(ctx, false);
                    let _gone = reset_segment.set(ctx, 0);
                    let _gone = reset_search.set(ctx, String::new());
                    reset_field.clear();
                })
                .child(button(spec::RESET_LABEL, false)),
        ));
        inside.push(placed(
            px(spec::APPLY_X) - FILTERS_LEFT,
            px(spec::BUTTONS_Y) - ROW2_TOP,
            px(spec::BUTTON_WIDTH),
            px(spec::CONTROL_HEIGHT),
            button(spec::APPLY_LABEL, true),
        ));
        card(px(spec::ROW2_HEIGHT), inside)
    }
}

/// The orders: the header and one keyed row for every order the filters and the search leave.
/// Its fields are all its `build` reads, so a rebuild of the page that changes none of them (a
/// hover in the sidebar, the export menu) skips the table (ADR-0412).
#[derive(Clone, PartialEq, StatelessView)]
struct OrdersCard {
    rows: usize,
    shown: Signal<Shown>,
    sorted: Signal<bool>,
    search: Signal<String>,
}

impl StatelessView for OrdersCard {
    fn build(&self, ctx: &dyn BuildContext) -> impl IntoView {
        let shown = self.shown.get(ctx);
        let sorted = self.sorted.get(ctx);
        let query = self.search.with(ctx, String::clone);
        let mut children = vec![table_header(self.sorted, sorted, true)];
        children.extend(
            visible_orders(self.rows, shown, &query, sorted)
                .into_iter()
                .map(|order| {
                    OrderRow {
                        key: ValueKey::new(order.number),
                        order,
                    }
                    .boxed()
                }),
        );
        Container::new()
            .decoration(card_decoration())
            .child(Column::new(children).cross_axis_alignment(CrossAxisAlignment::Stretch))
    }
}

/// The header of the orders: its column titles, and the amount title that sorts.
fn table_header(sort_signal: Signal<bool>, sorted: bool, rounded: bool) -> BoxedView {
    let amount = if sorted { spec::PRIMARY } else { spec::MUTED };
    let radius = if rounded {
        let top = Radius::circular(px(spec::CARD_RADIUS));
        BorderRadius::only(top, top, Radius::circular(0.0), Radius::circular(0.0))
    } else {
        BorderRadius::circular(0.0)
    };
    let title = |left: f32, label: &'static str| {
        centered_text(
            px(left),
            0.0,
            TABLE_HEADER_HEIGHT - 1.0,
            semibold(label, 12.0, spec::MUTED),
        )
    };
    Container::new()
        .height(TABLE_HEADER_HEIGHT)
        .decoration(
            BoxDecoration::with_color(rgb(spec::TABLE_HEADER_BG)).set_border_radius(Some(radius)),
        )
        .child(Stack::new(vec![
            title(spec::COL_ORDER, spec::COLUMNS[0]),
            title(spec::COL_CUSTOMER, spec::COLUMNS[1]),
            title(spec::COL_STATUS, spec::COLUMNS[2]),
            title(spec::COL_PROGRESS, spec::COLUMNS[3]),
            rule(spec::RULE, 0.0),
            Positioned::new(
                GestureDetector::new()
                    .on_tap(move |ctx| {
                        let _gone = sort_signal.update(ctx, |sorted| *sorted = !*sorted);
                    })
                    .child(
                        Container::new()
                            .alignment(Alignment::CENTER_RIGHT)
                            .child(semibold(spec::COLUMNS[spec::SORT_COLUMN], 12.0, amount)),
                    ),
            )
            .right(AMOUNT_RIGHT)
            .top(0.0)
            .width(px(spec::SORT_WIDTH))
            .height(TABLE_HEADER_HEIGHT - 1.0)
            .boxed(),
        ]))
        .boxed()
}

/// One order. Keyed by its number, so a sort moves its element; it holds its own hover, so the
/// pointer entering it rebuilds it alone, and a row whose order is equal skips the rebuild of the
/// card around it (ADR-0412).
#[derive(Clone, PartialEq, StatefulView)]
struct OrderRow {
    #[view(key)]
    key: ValueKey<u32>,
    order: spec::Order,
}

struct OrderRowState {
    hovered: Signal<bool>,
}

impl StatefulView for OrderRow {
    type State = OrderRowState;

    fn create_state(&self, ctx: &dyn LifecycleContext) -> Self::State {
        OrderRowState {
            hovered: ctx.signal(false),
        }
    }
}

impl ViewState<OrderRow> for OrderRowState {
    fn build(&self, view: &OrderRow, ctx: &dyn BuildContext) -> impl IntoView {
        let order = &view.order;
        let hovered = self.hovered.get(ctx);
        let (enter, leave) = (self.hovered, self.hovered);
        let (pill_color, ink) = order.status.colors();
        let fill = px(spec::PROGRESS_WIDTH) * f64::from(order.progress) / 100.0;
        let text_height = ORDER_ROW_HEIGHT - 1.0;
        let bar_top = (ORDER_ROW_HEIGHT - px(spec::PROGRESS_HEIGHT)) / 2.0;
        let column = px(spec::COL_PROGRESS);
        MouseRegion::new()
            .on_enter(move |ctx, _source, _at| enter.set(ctx, true))
            .on_exit(move |ctx, _source, _at| leave.set(ctx, false))
            .child(
                SizedBox::height(ORDER_ROW_HEIGHT).child(
                    Container::new()
                        .color(rgb(if hovered {
                            spec::ROW_HOVER
                        } else {
                            spec::CARD_BG
                        }))
                        .child(Stack::new(vec![
                            centered_text(
                                px(spec::COL_ORDER),
                                0.0,
                                text_height,
                                plain(order.number_text(), spec::FONT_SIZE, spec::MUTED),
                            ),
                            at(
                                px(spec::COL_CUSTOMER),
                                (ORDER_ROW_HEIGHT - px(spec::AVATAR)) / 2.0,
                                avatar(spec::AVATAR, order.avatar, &order.initials, 11.0),
                            ),
                            centered_text(
                                px(spec::COL_CUSTOMER) + 40.0,
                                0.0,
                                text_height,
                                plain(order.customer.clone(), spec::FONT_SIZE, spec::TEXT),
                            ),
                            Positioned::new(pill(
                                22.0,
                                10.0,
                                rgb(pill_color),
                                semibold(order.status.label(), 12.0, ink),
                            ))
                            .left(px(spec::COL_STATUS))
                            .top((text_height - 22.0) / 2.0)
                            .boxed(),
                            at(
                                column,
                                bar_top,
                                swatch(
                                    px(spec::PROGRESS_WIDTH),
                                    px(spec::PROGRESS_HEIGHT),
                                    spec::TRACK,
                                    3.0,
                                ),
                            ),
                            at(
                                column,
                                bar_top,
                                swatch(fill, px(spec::PROGRESS_HEIGHT), spec::PRIMARY, 3.0),
                            ),
                            Positioned::new(Align::new(Alignment::CENTER_RIGHT).child(semibold(
                                order.amount(),
                                spec::FONT_SIZE,
                                spec::TEXT,
                            )))
                            .right(AMOUNT_RIGHT)
                            .top(0.0)
                            .height(text_height)
                            .boxed(),
                            rule(spec::ROW_RULE, 0.0),
                        ])),
                ),
            )
    }
}

/// One message: an avatar, the author and the time on a line, and the body wrapped to the card.
#[derive(Clone, StatelessView)]
struct MessageCard {
    #[view(key)]
    key: ValueKey<u32>,
    message: spec::Message,
}

impl StatelessView for MessageCard {
    fn build(&self, _ctx: &dyn BuildContext) -> impl IntoView {
        let message = &self.message;
        let (down, across) = spec::MESSAGE_PADDING;
        let line = px(spec::MESSAGE_LINE);
        let avatar_gap = px(spec::MESSAGE_TEXT_X) - px(across) - px(spec::MESSAGE_AVATAR);
        let body = Text::new(message.body.clone()).style(
            TextStyle::new()
                .with_font_size(px(spec::FONT_SIZE))
                .with_height(line / px(spec::FONT_SIZE))
                .with_color(rgb(spec::TEXT)),
        );
        Container::new()
            .padding(EdgeInsets::symmetric(px(down), px(across)))
            .decoration(card_decoration())
            .child(
                Row::new((
                    avatar(
                        spec::MESSAGE_AVATAR,
                        message.avatar,
                        &message.initials,
                        13.0,
                    ),
                    SizedBox::width(avatar_gap),
                    Expanded::new(
                        Column::new((
                            SizedBox::height(line).child(
                                Row::new((
                                    semibold(message.author.clone(), spec::FONT_SIZE, spec::TEXT),
                                    SizedBox::width(8.0),
                                    plain(message.time.clone(), 13.0, spec::MUTED),
                                ))
                                .cross_axis_alignment(CrossAxisAlignment::Center),
                            ),
                            body,
                        ))
                        .cross_axis_alignment(CrossAxisAlignment::Start),
                    ),
                ))
                .cross_axis_alignment(CrossAxisAlignment::Start),
            )
    }
}
