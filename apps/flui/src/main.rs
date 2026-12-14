//! FLUI under gui-bench: one window per run that shows the scenario the command line names.

#[path = "../../shared/cli.rs"]
mod cli;
mod dashboard;
#[path = "../../shared/dashboard.rs"]
mod spec;

const NAME: &str = "flui-bench";

fn main() -> Result<(), flui::LaunchError> {
    let scenario = cli::from_env(NAME);
    let config = flui::app::AppConfig::new()
        .title(scenario.title())
        .size(spec::WINDOW.0 as u32, spec::WINDOW.1 as u32);
    flui::Application::new()
        .config(config)
        .run(dashboard::BenchApp::new(scenario))
}
