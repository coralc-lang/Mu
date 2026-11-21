@extern fn log_error(message: str);
@extern fn set_score(score: u32, label: str);

fn run(score: u32) {
    set_score(score, "done");
    log_error("offline");
}
