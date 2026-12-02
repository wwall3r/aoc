package main

import "core:fmt"
import "core:log"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:time"
import "core:unicode/utf8"

Error :: enum u8 {
	ArgsError         = 1,
	FileNotFoundError = 2,
	PartArgError      = 3,
}


main :: proc() {
	exit_code := 0
	defer os.exit(exit_code)

	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintfln("=== %v allocations not freed: ===", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintfln("- %v bytes @ %v", entry.size, entry.location)
				}
			}

			mem.tracking_allocator_destroy(&track)
		}
	}

	logger := log.create_console_logger()
	defer log.destroy_console_logger(logger)
	context.logger = logger

	err := run()

	exit_code = 0 if err == nil else int(err)

	messages := [Error]string {
		.ArgsError         = "must provide part and input, e.g.: odin run . -- 1 input",
		.PartArgError      = "Part should be either 1, 2, or 0 for both",
		.FileNotFoundError = "Failed to load file",
	}

	if err != nil {
		log.errorf("%v: %s", err, messages[err])
	}
}


run :: proc() -> (err: Error) {
	if len(os.args) < 3 {
		return .ArgsError
	}

	part, ok := strconv.parse_int(os.args[1], 10)
	if !ok || part < 0 || part > 2 {
		return .PartArgError
	}

	file := os.args[2]

	log.debug("part:", part, "file:", file)

	data, read_err := os.read_entire_file(file, context.allocator)
	if read_err != nil {
		return .FileNotFoundError
	}
	defer delete(data)

	input := string(data)

	if part == 0 || part == 1 {
		part1(input)
	}

	if part == 0 || part == 2 {
		part2(input)
	}

	return nil
}


ORDER := "roygbv"

part1 :: proc(input: string) {
	start := time.now()

	input := strings.trim_space(input)
	input_runes := utf8.string_to_runes(input)
	defer delete(input_runes)

	runtime := time.since(start)
	log.info("Parsed in", runtime)
	start = time.now()

	total := compute_distance(input_runes)

	runtime = time.since(start)
	log.info("Solved in", runtime, total)
}

compute_distance :: proc(input: []rune) -> int {
	position := 0
	distance := 0
	total := 0
	next_position := 0
	order_length := len(ORDER)

	for waypoint in input {
		next_position = strings.index_rune(ORDER, waypoint)

		if next_position <= position {
			next_position += order_length
		}

		distance = next_position - position
		total += distance

		// fmt.println("next", next_position, "d", distance, "t", total)
		position = next_position %% order_length
	}

	return total
}


part2 :: proc(input: string) {
	start := time.now()

	input := strings.trim_space(input)

	order_length := len(ORDER)
	input_runes := utf8.string_to_runes(input)
	defer delete(input_runes)

	// best order here is ORDER walked backwards from r
	// aka if you're out of moves to the same waypoint (a full loop of 6), then the
	// next furthest jump is the one behind you
	first, _ := strings.substring_to(ORDER, 1)
	rest, _ := strings.substring_from(ORDER, 1)
	rest_reversed := strings.reverse(rest)
	defer delete(rest_reversed)
	best := strings.concatenate({first, rest_reversed})
	defer delete(best)

	runtime := time.since(start)
	log.info("Parsed in", runtime)
	start = time.now()

	// sort all moves by best move order

	// odin does not have closures, so we assign context.usr_ptr so we can make
	// use of the value by restoring the value from the pointer
	context.user_ptr = &best

	slice.sort_by(input_runes, proc(i, j: rune) -> bool {
		best := (cast(^string)context.user_ptr)^
		return strings.index_rune(best, i) < strings.index_rune(best, j)
	})

	// compute distance
	total := compute_distance(input_runes)

	runtime = time.since(start)
	log.info("Solved in", runtime, total)
}
