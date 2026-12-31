#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Service status and bootup settings

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'svc_title'}, "", undef, 1, 1);
&acl_can('service') || &error($text{'eacl'});

if ($in{'saved'}) {
	print &ui_alert($text{'svc_saved'}, 'success');
	}

my $running = &is_running();
my $pid = $running ? &get_service_pid() : undef;
print &ui_subheading($text{'svc_status'});
print &ui_alert($running ? &text('index_running', $pid) :
			   $text{'index_stopped'},
		$running ? 'success' : 'warning');

print &ui_buttons_start();
if ($running) {
	print &ui_buttons_row("service_stop.cgi", $text{'index_stop'},
			      $text{'index_stopdesc'});
	print &ui_buttons_row("service_restart.cgi", $text{'index_restart'},
			      $text{'index_restartdesc'});
	}
else {
	print &ui_buttons_row("service_start.cgi", $text{'index_start'},
			      $text{'index_startdesc'});
	}
print &ui_buttons_row("service_reload.cgi", $text{'index_reload'},
		      $text{'index_reloaddesc'});
print &ui_buttons_end();

my $unit = $config{'init_script'};
my $boot = &atboot_status();
print &ui_subheading($text{'svc_boot'});
if (!defined($boot)) {
	print &ui_alert(&text('svc_eservice', &html_escape($unit)),
			'warning');
	}
else {
	print &ui_form_start("save_boot.cgi", "post");
	print &ui_table_start($text{'svc_startatboot'});
	print &ui_table_row($text{'svc_boot'},
		$boot ? $text{'svc_atboot'} : $text{'svc_noatboot'});
	print &ui_table_row($text{'svc_startatboot'},
		&ui_yesno_radio("boot", $boot));
	print &ui_table_end();
	print &ui_form_end([ [ undef, $text{'save'} ] ]);
	}

&ui_print_footer("index.cgi", $text{'index_return'});
