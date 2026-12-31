#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Check if asterisk is installed

require './asterisk_manager-lib.pl';
my $err = &check_asterisk();
if ($err) {
	print "The asterisk command $err is not installed on this system.\n";
	exit(1);
	}
else {
	print "asterisk found\n";
	exit(0);
	}
